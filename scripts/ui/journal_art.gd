extends RefCounted
## Small printed illustrations. Keep the vector masters independent of the
## journal's zoom and share the raster between the list, comparison and chart.
static var plates:Dictionary={}

const PAINT="""<defs>
<linearGradient id="hull" x2="0" y2="1"><stop stop-color="#28726e"/><stop offset="1" stop-color="#0e343e"/></linearGradient>
<linearGradient id="brass" x2=".25" y2="1"><stop stop-color="#fff2a2"/><stop offset=".47" stop-color="#f9b736"/><stop offset="1" stop-color="#c26a23"/></linearGradient>
<linearGradient id="linen" x2=".8" y2=".4"><stop stop-color="#ddb57a"/><stop offset=".47" stop-color="#fffef1"/><stop offset="1" stop-color="#f4dfa7"/></linearGradient>
<linearGradient id="oak" x2="0" y2="1"><stop stop-color="#e29950"/><stop offset=".5" stop-color="#a25329"/><stop offset="1" stop-color="#632d22"/></linearGradient>
<linearGradient id="steel" x2=".45" y2="1"><stop stop-color="#ecffff"/><stop offset=".55" stop-color="#8faeae"/><stop offset="1" stop-color="#456070"/></linearGradient>
</defs>"""

static func plate(key:String,body:Callable,w:int,h:int,density:=2)->Texture2D:
	if plates.has(key):return plates[key]
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'%[w*density,h*density,w,h]
	svg+=PAINT+'<g stroke-linecap="round" stroke-linejoin="round">'+body.call()+'</g></svg>'
	var bitmap:=Image.new()
	var result:=bitmap.load_svg_from_string(svg,2.)
	assert(result==OK,"Invalid journal artwork "+key)
	bitmap.resize(w*density,h*density,Image.INTERPOLATE_LANCZOS)
	bitmap.fix_alpha_edges()
	bitmap.generate_mipmaps()
	var texture:=ImageTexture.create_from_image(bitmap)
	plates[key]=texture
	return texture

static func fit(canvas:Control,texture:Texture2D):
	var ratio:=canvas.size/texture.get_size()
	var extent:=texture.get_size()*minf(ratio.x,ratio.y)
	canvas.draw_texture_rect(texture,Rect2((canvas.size-extent)*.5,extent),false)
