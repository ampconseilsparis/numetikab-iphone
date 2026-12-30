"""Dessine l'icône de l'application : le petit robot, sur la nuit.   python3 outils/icone.py"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

COTE, FIN = 1024, 4
T = COTE * FIN


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def melange(a, b, k):
    return tuple(round(x + (y - x) * k) for x, y in zip(a, b))


def degrade(arrets, k):
    for (p, a), (q, b) in zip(arrets, arrets[1:]):
        if k <= q:
            return melange(a, b, (k - p) / (q - p))
    return arrets[-1][1]


def nuit():
    """Une lueur bleue derrière la tête, qui s'éteint vers les coins."""
    petit = 256
    image = Image.new("RGB", (petit, petit))
    arrets = [(0, rgb("#2B63B4")), (0.5, rgb("#17386F")), (1, rgb("#0B1A36"))]
    for y in range(petit):
        for x in range(petit):
            d = math.hypot((x / petit - 0.5) / 0.72, (y / petit - 0.46) / 0.72)
            image.putpixel((x, y), degrade(arrets, min(1, d)))
    return image.resize((T, T), Image.BICUBIC)


def robot(image):
    # Le dessin tient dans 48 sur 40, comme dans l'application.
    e = T * 0.7 / 48
    x0, y0 = (T - 48 * e) / 2, (T - 40 * e) / 2 + 0.2 * e
    boite = lambda x, y, l, h: [x0 + x * e, y0 + y * e, x0 + (x + l) * e, y0 + (y + h) * e]
    rond = lambda x, y, r: boite(x - r, y - r, 2 * r, 2 * r)

    ombre = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    ImageDraw.Draw(ombre).ellipse(boite(7, 36.6, 34, 5), fill=(3, 9, 24, 150))
    image.paste(ombre.filter(ImageFilter.GaussianBlur(e * 1.1)), (0, 0), ombre.filter(ImageFilter.GaussianBlur(e * 1.1)))

    d = ImageDraw.Draw(image)
    acier = rgb("#8FA6D6")
    for x in (15, 33):
        d.ellipse(rond(x, 35, 4.4), fill=rgb("#0A1730"))
        d.ellipse(rond(x, 35, 1.5), fill=rgb("#A9BCE2"))
    d.rounded_rectangle(boite(23.1, 3, 1.8, 7), radius=0.9 * e, fill=acier)
    lueur = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    ImageDraw.Draw(lueur).ellipse(rond(24, 3, 4.6), fill=rgb("#FFE45C") + (150,))
    lueur = lueur.filter(ImageFilter.GaussianBlur(e * 1.2))
    image.paste(lueur, (0, 0), lueur)
    d.ellipse(rond(24, 3, 2.6), fill=rgb("#FFE45C"))
    for x in (0.8, 41.2):
        d.rounded_rectangle(boite(x, 14.5, 6, 11), radius=3 * e, fill=acier)

    # La coque, éclairée par le dessus.
    coque = boite(4.6, 8, 38.8, 25)
    masque = Image.new("L", (T, T), 0)
    ImageDraw.Draw(masque).rounded_rectangle(coque, radius=9.5 * e, fill=255)
    lumiere = Image.new("RGB", (1, 256))
    for y in range(256):
        lumiere.putpixel((0, y), degrade([(0, rgb("#FFFFFF")), (0.55, rgb("#E4ECFB")), (1, rgb("#A9BCE2"))], y / 255))
    bande = Image.new("RGB", (T, T))
    bande.paste(lumiere.resize((T, round(coque[3] - coque[1])), Image.BICUBIC), (0, round(coque[1])))
    image.paste(bande, (0, 0), masque)
    d.rounded_rectangle(boite(9, 12, 30, 17), radius=6.5 * e, fill=rgb("#061126"))

    yeux = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    y = ImageDraw.Draw(yeux)
    for x in (15.6, 28):
        y.rounded_rectangle(boite(x - 0.8, 16.2, 6, 8.6), radius=2.2 * e, fill=rgb("#5EEAD4") + (130,))
    yeux = yeux.filter(ImageFilter.GaussianBlur(e * 0.9))
    image.paste(yeux, (0, 0), yeux)
    for x in (15.6, 28):
        d.rounded_rectangle(boite(x, 17, 4.4, 7), radius=1.4 * e, fill=rgb("#5EEAD4"))


image = nuit()
robot(image)
sortie = Path(__file__).resolve().parent.parent / "App/Images.xcassets/AppIcon.appiconset/Icone.png"
image.resize((COTE, COTE), Image.LANCZOS).save(sortie, optimize=True)
print(sortie.name, sortie.stat().st_size // 1024, "Ko")
