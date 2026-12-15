"""Packs extension/rotta-wa into the chat assets (downloaded from the group card)."""
import pathlib, zipfile
root = pathlib.Path(__file__).resolve().parent / 'rotta-wa'
out = pathlib.Path(__file__).resolve().parent.parent / 'app/javascript/dashboard/assets/rotta-wa/rotta-controller-whatsapp.zip'
out.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for f in sorted(root.rglob('*')):
        if f.is_file():
            z.write(f, 'Rotta Controller WhatsApp/' + f.relative_to(root).as_posix())
print(out, out.stat().st_size)
