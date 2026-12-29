#!/usr/bin/env python3
"""Writes qml/Fili/UI/FiliHiddenFont.qml: a font whose every glyph is empty and has no width. The block editor draws the
comments of Fili Layout with it, so that they stay in the text being edited without a trace on the screen. The font is in the
QML itself: CXX-Qt does not register the other resources of a library. Needs fontTools."""
import base64, io, pathlib
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

out = pathlib.Path(__file__).resolve().parent.parent / "qml/Fili/UI/FiliHiddenFont.qml"
glyphs = [".notdef", "none"]
font = FontBuilder(1000, isTTF=True)
font.setupGlyphOrder(glyphs)
# Latin, Greek and Cyrillic: the names of the styles
font.setupCharacterMap({c: "none" for c in range(0x20, 0x530)})
empty = TTGlyphPen(None).glyph()
font.setupGlyf({g: empty for g in glyphs})
font.setupHorizontalMetrics({g: (0, 0) for g in glyphs})
font.setupHorizontalHeader(ascent=800, descent=-200)
font.setupNameTable({"familyName": "Fili Hidden", "styleName": "Regular"})
font.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
font.setupPost()
data = io.BytesIO()
font.save(data)
out.write_text(f"""// Written by scripts/make-hidden-font.py: the font "Fili Hidden", empty glyphs without a width
import QtQuick

FontLoader {{
    source: "data:font/ttf;base64,{base64.b64encode(data.getvalue()).decode()}"
}}
""")
