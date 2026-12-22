"""Finder layout for dmgbuild. No Finder automation or permissions required."""
import os

app = defines["app"]
name = os.path.basename(app)
format = "UDZO"
files = [app]
background = defines["art"]
window_rect = ((160, 120), (420, 238))
icon_size = 128
text_size = 14
icon_locations = {name: (210, 100)}
