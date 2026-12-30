# SPDX-License-Identifier: MIT
extends SceneTree
## PS5 home-screen art for an app's sce_sys folder:
##   icon0.png  512x512 tile icon (your icon centred on a solid colour; the system shows it opaque)
##   pic0.dds   3840x2160 BC7: the picture behind the tile on the home screen (cover-cropped)
##   pic1.dds   3840x2160 BC7: the system splash, shown until the game's first frame (logo on black)
## plus 1920x1080 PNG copies of pic0 / pic1.
##
##   godot --headless --script tools/make_home_art.gd -- <out dir> <icon> <background> <logo> [#icon_bg]
## Images are PNG, JPG, WebP or SVG (rendered at the size it is used at); the background can also be
## a colour such as "#478cbf".

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 4:
		push_error("usage: -- <out dir> <icon.png> <background.png> <logo.png> [#icon_bg]")
		quit(1)
		return
	var out: String = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	var icon := _load(a[1], 440)
	var tile := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	tile.fill(Color(a[4]) if a.size() > 4 else Color("#0b0d10"))
	var k := 440.0 / maxf(icon.get_width(), icon.get_height())
	icon.resize(int(icon.get_width() * k), int(icon.get_height() * k), Image.INTERPOLATE_LANCZOS)
	icon.convert(Image.FORMAT_RGBA8)
	tile.blend_rect(icon, Rect2i(Vector2i.ZERO, icon.get_size()), (Vector2i(512, 512) - icon.get_size()) / 2)
	tile.convert(Image.FORMAT_RGB8)
	tile.save_png(out.path_join("icon0.png"))
	_save(_cover(_background(a[2]), Vector2i(3840, 2160)), out, "pic0")
	var logo := _load(a[3], 1500)
	var pic1 := Image.create(3840, 2160, false, Image.FORMAT_RGBA8)
	pic1.fill(Color.BLACK)
	var lw := 1500
	logo.resize(lw, int(lw * logo.get_height() / float(logo.get_width())), Image.INTERPOLATE_LANCZOS)
	logo.convert(Image.FORMAT_RGBA8)
	pic1.blend_rect(logo, Rect2i(Vector2i.ZERO, logo.get_size()), (Vector2i(3840, 2160) - logo.get_size()) / 2)
	_save(pic1, out, "pic1")
	print("home art in ", out)
	quit()


## An image; an SVG is rendered so that its larger side is `size` pixels.
func _load(path: String, size: int) -> Image:
	if path.get_extension().to_lower() != "svg":
		return Image.load_from_file(path)
	var svg := FileAccess.get_file_as_bytes(path)
	var probe := Image.new()
	probe.load_svg_from_buffer(svg, 1.0)
	var img := Image.new()
	img.load_svg_from_buffer(svg, size / float(maxi(probe.get_width(), probe.get_height())))
	return img


func _background(arg: String) -> Image:
	if arg.begins_with("#"):
		var img := Image.create(16, 9, false, Image.FORMAT_RGBA8)
		img.fill(Color(arg))
		return img
	return _load(arg, 3840)


func _cover(img: Image, size: Vector2i) -> Image:
	var s := maxf(size.x / float(img.get_width()), size.y / float(img.get_height()))
	img.resize(int(ceil(img.get_width() * s)), int(ceil(img.get_height() * s)), Image.INTERPOLATE_LANCZOS)
	return img.get_region(Rect2i((img.get_size() - size) / 2, size))


func _save(img: Image, out: String, name: String) -> void:
	img.convert(Image.FORMAT_RGBA8)
	var png := img.duplicate() as Image
	png.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	png.convert(Image.FORMAT_RGB8)
	png.save_png(out.path_join(name + ".png"))
	img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB)
	_write_dds(img, out.path_join(name + ".dds"))


## DDS with a DX10 header for BC7_UNORM (DXGI 98), one mip, as the system reads it.
func _write_dds(img: Image, path: String) -> void:
	var data := img.get_data()
	var h := PackedByteArray()
	h.resize(148)
	h.encode_u32(0, 0x20534444)               # "DDS "
	h.encode_u32(4, 124)
	h.encode_u32(8, 0x000A1007)               # caps | height | width | pixelformat | mipcount | linearsize
	h.encode_u32(12, img.get_height())
	h.encode_u32(16, img.get_width())
	h.encode_u32(20, data.size())
	h.encode_u32(24, 1)                       # depth
	h.encode_u32(28, 1)                       # mip count
	h.encode_u32(76, 32)                      # pixel format size
	h.encode_u32(80, 4)                       # FOURCC
	h.encode_u32(84, 0x30315844)              # "DX10"
	h.encode_u32(108, 0x1000)                 # caps: texture
	h.encode_u32(128, 98)                     # DXGI_FORMAT_BC7_UNORM
	h.encode_u32(132, 3)                      # texture 2D
	h.encode_u32(140, 1)                      # array size
	h.encode_u32(144, 1)                      # alpha mode: straight
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(h)
	f.store_buffer(data)
