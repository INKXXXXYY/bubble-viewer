from PIL import Image, ImageFilter

SRC = r"C:\Users\hqy0309\Desktop\项目\bubble_view\wp_c0.jpg"
OUT = r"C:\Users\hqy0309\Desktop\项目\bubble_view\wall_phone.jpg"
W, H = 1080, 2340

src = Image.open(SRC).convert("RGB")
sw, sh = src.size

# background: cover the screen, then blur hard so it reads as texture, not a photo
scale = max(W / sw, H / sh)
bg = src.resize((int(sw * scale) + 1, int(sh * scale) + 1), Image.LANCZOS)
bx = (bg.width - W) // 2
by = (bg.height - H) // 2
bg = bg.crop((bx, by, bx + W, by + H)).filter(ImageFilter.GaussianBlur(38))

# foreground: fit the whole picture to the screen width, centred vertically
fw = W
fh = int(sh * (W / sw))
fg = src.resize((fw, fh), Image.LANCZOS)

canvas = bg.copy()
top = (H - fh) // 2
canvas.paste(fg, (0, top))

# soft fade at the top/bottom edges so the seam is not a hard line
canvas.save(OUT, quality=92)
print("saved", OUT, canvas.size, "fg", fw, fh)
