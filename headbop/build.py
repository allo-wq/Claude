import base64,pathlib
d=pathlib.Path(__file__).parent
u=lambda f,t:'data:'+t+';base64,'+base64.b64encode((d/f).read_bytes()).decode()
s=(d/'src.html').read_text().replace('__IMG__',u('source.jpg','image/jpeg')).replace('__MASK__',u('mask.png','image/png')).replace('__PLATE__',u('plate.jpg','image/jpeg'))
(d/'index.html').write_text(s)
