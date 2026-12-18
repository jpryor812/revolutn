shader_type spatial;
varying vec3 p;
void vertex(){float rib=sin(VERTEX.y*.19+atan(VERTEX.x,VERTEX.z)*7.0);VERTEX+=NORMAL*rib*.6;p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 float ribs=sin(p.y*.32+sin(p.x*.19+p.z*.13)*2.4);
 float cells=sin(p.x*.41+sin(p.z*.29))*sin(p.y*.63+p.z*.32);
 float seam=pow(max(0.0,1.0-abs(cells)*8.0),5.0);
 ALBEDO=mix(vec3(.038,.045,.041),vec3(.19,.095,.065),smoothstep(-.3,.8,ribs));
 ROUGHNESS=.48+cells*.16;METALLIC=.12;
 EMISSION=vec3(.38,.11,.025)*seam*(.45+.12*sin(TIME*.6+p.y*.1));
}
