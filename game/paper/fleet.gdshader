shader_type canvas_item;
render_mode unshaded;
#include "sun.gdshaderinc"
uniform bool mirror;
uniform bool chain;
uniform bool tilted;
uniform vec2 pivot;
uniform vec2 eye;
uniform float zoom;
uniform float angle;
uniform float foreshorten;
uniform float falloff;
varying vec2 mooring;
varying vec4 tint;

void vertex(){
	tint=COLOR;
	if(mirror){
		// 倒影和接触阴影单独落在水面上，不会盖住铁索和相邻的船。
		VERTEX=VERTEX*vec2(1.65,.84)+vec2(0.,1.52);
	}
	mooring=vec2(0.);
	if(tilted){
		vec2 r=(MODEL_MATRIX[3].xy-pivot)/zoom;
		float dy=r.y/(foreshorten+falloff*r.y);
		mooring=eye+vec2(r.x*(1.-falloff*dy)-angle*dy,dy);
	}
}
void fragment(){
	vec4 c=texture(TEXTURE,UV);
	if(mirror){
		vec2 p=(UV-.5)*vec2(1.65,.84)+vec2(0.,.095);
		float d=max(0.,p.y);
		float ripple=sin(45.*d+time_s*3.+mooring.x*2.1)+.54*sin(81.*d-time_s*3.4+mooring.y);
		vec2 sample_at=vec2(.5+p.x+(.022+.061*d)*ripple,1.-2.15*d);
		vec4 reflected=texture(TEXTURE,clamp(sample_at,vec2(.001),vec2(.999)));
		float mask=step(.0,p.y)*step(abs(.5-sample_at.x),.5)*(1.-smoothstep(.0,.46,d));
		float glimmer=mask*reflected.a*(.39+.09*ripple);
		vec2 q=(p-vec2(.063,-.055))*vec2(1.55,4.05);
		float shadow=.88*exp(-1.2*dot(q,q));
		float alpha=glimmer+shadow*(1.-glimmer);
		vec3 water=vec3(.018,.065,.129);
		c=vec4(mix(water,reflected.rgb*vec3(.67,.77,.83)*(1.-evening*.57),glimmer/max(.001,alpha)),alpha);
	}else if(chain && fx>.0){
		// 仅由链环原有的透明边界取受光面。压暗背光一沿，避免白链融入波峰。
		float up=texture(TEXTURE,UV-vec2(0.,.0625)).a;
		float dn=texture(TEXTURE,UV+vec2(0.,.0625)).a;
		if(c.a>.0){
			c.rgb*=.89+.24*dn-.23*up;
			c.rgb=mix(c.rgb,c.rgb*vec3(.60,.70,.89),evening);
		}else{
			c=vec4(.024,.088,.152,up*.50);
		}
	}else if(c.a>.0 && fx>.0){
		// 白帆与舷板的固有明暗来自原帧配色，船底仍反映少量冷色水光。
		vec2 pixel=(floor(UV*16.)+.5)/16.;
		float low=smoothstep(.57,1.,pixel.y);
		c.rgb+=vec3(.026,.105,.142)*low*low;
		c.rgb=light_at(c.rgb,mooring,1.-pixel.y,smoothstep(5.,15.,eye.y-mooring.y),0.);
	}
	COLOR=c*tint;
}
