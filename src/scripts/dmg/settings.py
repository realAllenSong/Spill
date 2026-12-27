# dmgbuild settings: the disk image's window (see scripts/dmg.sh).
app = defines["app"]
files = [app]
background = defines["background"]
icon = defines["icon"]
format = "UDZO"
filesystem = "APFS"
window_rect = ((200, 180), (560, 460))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 144
text_size = 13
icon_locations = {"Spill.app": (280, 206)}
