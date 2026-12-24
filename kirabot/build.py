"""Builds KiraBot.lua from src/KiraBot.code.lua and KiraBot.model.

    python3 build.py                 writes KiraBot.lua for the KiraBot.model that is already here
    python3 build.py ORIGINAL        first makes KiraBot.model from the original
                                     KIRABOT_MENU_MODIFIE.lua.txt (needs numpy)

The model holds one byte per weight. Every 32 weights of a column share a scale. Layout per layer, little endian:
for each input its scales (uint16: 5 bits exponent, 11 bits fraction) and then its weights (int8); after the inputs
the bias and, except for the last layer, the gain and the shift (float32). Zeros fill it up to a multiple of 12 bytes.
"""
import base64
import hashlib
import pathlib
import re
import struct
import sys

HERE = pathlib.Path(__file__).resolve().parent
MODEL = HERE / 'KiraBot.model'
LAYERS = [(109, 512), (512, 512), (512, 512), (512, 512), (512, 1024), (1024, 512), (512, 512), (512, 512), (512, 512), (512, 90)]
FLOATS = 2738778
BLOCK = 32
LINE = 8192


def shrink(path):
    import numpy as np

    # The original keeps every row of weights as decimal text in a [=[ ]=] block.
    text = path.read_text(encoding='utf-8')
    numbers = np.array(' '.join(re.findall(r'\[=\[(.*?)\]=\]', text, re.S)).replace(',', ' ').split(), dtype=np.float32)
    if len(numbers) != FLOATS:
        sys.exit(f'{path}: found {len(numbers)} weights, expected {FLOATS}')
    out, at = [], 0
    for index, (inputs, outputs) in enumerate(LAYERS):
        weights = numbers[at:at + inputs * outputs].reshape(outputs, inputs).astype(np.float64)
        at += inputs * outputs
        scales, values = [], []
        for row in range(0, outputs, BLOCK):
            block = weights[row:row + BLOCK]
            peak = np.maximum(np.abs(block).max(axis=0), 1e-6)
            best = None
            # A smaller scale cuts off the largest weights and stores the others more finely.
            for part in np.linspace(0.3, 1, 29):
                fraction, exponent = np.frexp(peak * part / 127)
                mantissa = np.minimum(np.rint(fraction * 4096), 4095)
                scale = np.ldexp(mantissa, exponent - 12)
                code = (exponent + 24).astype(int) << 11 | mantissa.astype(int) - 2048
                value = np.clip(np.rint(block / scale), -127, 127)
                error = ((value * scale - block) ** 2).sum(axis=0)
                if best is None:
                    best = [error, code, value]
                else:
                    better = error < best[0]
                    best = [np.where(better, new, old) for new, old in zip((error, code, value), best)]
            assert best[1].min() >= 0 and best[1].max() < 65536
            scales.append(best[1])
            values.append(best[2])
        scales, values = np.array(scales).astype('<u2'), np.concatenate(values).astype(np.int8)
        for column in range(inputs):
            out += [scales[:, column].tobytes(), values[:, column].tobytes()]
        size = outputs * (3 if index < len(LAYERS) - 1 else 1)
        out.append(numbers[at:at + size].astype('<f4').tobytes())
        at += size
    model = b''.join(out)
    model += bytes(-len(model) % 12)
    encoded = base64.b64encode(model).decode()
    MODEL.write_text('\n'.join(encoded[i:i + LINE] for i in range(0, len(encoded), LINE)), encoding='ascii', newline='\n')


def main():
    if len(sys.argv) > 1:
        shrink(pathlib.Path(sys.argv[1]))
    model = base64.b64decode(''.join(MODEL.read_text(encoding='ascii').split()), validate=True)
    values = {
        '@MODEL_BYTES@': str(len(model)),
        '@MODEL_SUM@': str(sum(struct.unpack(f'>{len(model) // 4}I', model))),
        '@MODEL_ID@': hashlib.sha256(model).hexdigest()[:8],
    }
    code = (HERE / 'src' / 'KiraBot.code.lua').read_text(encoding='utf-8')
    for name, value in values.items():
        if code.count(name) != 1:
            sys.exit(f'src/KiraBot.code.lua must contain {name} exactly once')
        code = code.replace(name, value)
    target = HERE / 'KiraBot.lua'
    target.write_text(code, encoding='utf-8', newline='\n')
    print(f'{target}: {target.stat().st_size} bytes, {MODEL.name}: {MODEL.stat().st_size} bytes, id {values["@MODEL_ID@"]}')


if __name__ == '__main__':
    main()
