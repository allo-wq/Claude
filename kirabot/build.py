"""Puts the model into the script.

    python3 build.py ORIGINAL        weights from the original KIRABOT_MENU_MODIFIE.lua.txt
    python3 build.py                 weights from the KiraBot.lua that is already here

Reads src/KiraBot.code.lua and writes KiraBot.lua.
"""
import base64
import hashlib
import pathlib
import re
import struct
import sys

HERE = pathlib.Path(__file__).resolve().parent
FLOATS = 2738778
LINE = 8192


def read_model(path):
    text = path.read_text(encoding='utf-8')
    packed = re.search(r'startBot, \[=\[([A-Za-z0-9+/\s]+)\]=\]', text)
    if packed:
        return base64.b64decode(''.join(packed[1].split()), validate=True)
    # The original keeps every row of weights as decimal text in a [=[ ]=] block.
    numbers = ' '.join(re.findall(r'\[=\[(.*?)\]=\]', text, re.S)).replace(',', ' ').split()
    return struct.pack(f'>{len(numbers)}f', *map(float, numbers))


def main():
    source = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / 'KiraBot.lua'
    model = read_model(source)
    if len(model) != FLOATS * 4:
        sys.exit(f'{source}: found {len(model) / 4:.0f} weights, expected {FLOATS}')
    code = (HERE / 'src' / 'KiraBot.code.lua').read_text(encoding='utf-8')
    if code.count('@MODEL@') != 1:
        sys.exit('src/KiraBot.code.lua must contain @MODEL@ exactly once')
    text = base64.b64encode(model).decode()
    lines = '\n'.join(text[i:i + LINE] for i in range(0, len(text), LINE))
    target = HERE / 'KiraBot.lua'
    target.write_text(code.replace('@MODEL@', lines), encoding='utf-8', newline='\n')
    if read_model(target) != model:
        sys.exit('The written model differs from the source')
    print(f'{target}: {target.stat().st_size} bytes, model sha256 {hashlib.sha256(model).hexdigest()[:16]}')


if __name__ == '__main__':
    main()
