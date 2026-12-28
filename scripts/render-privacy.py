#!/usr/bin/env python3
"""Render the same offline policy bundled in Foil as a static HTML page."""
from html import escape
from pathlib import Path
import sys

policy = Path(__file__).resolve().parents[1] / "FoiliOS/FoilIOSApp/PrivacyPolicy.txt"
parts = policy.read_text(encoding="utf-8").strip().split("\n\n")
page = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Privacy policy · Foil Dictation for iPhone and iPad</title>
<style>
:root {color-scheme:light dark;font:112.5%/1.6 -apple-system,BlinkMacSystemFont,system-ui,sans-serif}
body {margin:0 auto;max-width:39rem;padding:clamp(1.2rem,5vw,4rem) 1.2rem 4rem}
h1,h2 {line-height:1.18;letter-spacing:-.026em;text-wrap:balance}
h1 {font-size:clamp(2rem,6vw,3rem);margin:.25rem 0 .5rem}
h2 {margin:2rem 0 .6rem;font-size:1.3rem}
p {margin:.5rem 0}a {text-underline-offset:.2em}
header {border-bottom:1px solid #80808070;padding-bottom:1.3rem}
</style>
</head>
<body>
<main>
"""
for index, part in enumerate(parts):
    heading, body = map(escape, part.split("\n", 1))
    if index == 0:
        page += f"<header><strong>{heading}</strong><h1>Privacy policy</h1><p>{body}</p></header>\n"
    else:
        page += f"<section><h2>{heading}</h2><p>{body}</p></section>\n"
page += '<p><a href="https://console.groq.com/docs/your-data">Groq data handling</a></p>\n</main></body></html>\n'
sys.stdout.write(page)
