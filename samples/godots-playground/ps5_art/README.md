# PS5 home-screen art of Godot's Playground

`icon.svg` and `logo.svg` are the Godot logo by Andrea Calabró, from `misc/logo/` of the Godot source,
licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). `logo.svg` is altered: its text is
light, to read on the black system splash.

    godot --headless --script tools/make_home_art.gd -- <app>/sce_sys \
        samples/hello-3d/ps5_art/icon.svg "#2b3546" samples/hello-3d/ps5_art/logo.svg "#363d52"

`keyart.png`, the picture behind the tile, is rendered from the game by `tools/keyart.tscn`:

    godot --path samples/godots-playground --resolution 1920x1080 res://tools/keyart.tscn -- "$PWD/samples/godots-playground/ps5_art/keyart.png"
    godot --headless --script tools/make_home_art.gd -- <app>/sce_sys \
        samples/godots-playground/ps5_art/icon.svg samples/godots-playground/ps5_art/keyart.png \
        samples/godots-playground/ps5_art/logo.svg "#2b3546"
