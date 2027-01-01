shader_type canvas_item;
render_mode unshaded;
#include "res://game/battle/battle_color.gdshaderinc"
#include "res://game/battle/battle_light.gdshaderinc"
#include "res://game/rendering/sunbeams.gdshaderinc"
#include "res://game/battle/battle_burning.gdshaderinc"

uniform vec2 hit_uv = vec2(0.0);

void fragment() {
	vec2 st = clamp(UV - hit_uv, vec2(0.), vec2(1.));
	float distance_from_sky=st.y*span.y-horizon;
	float heat=fire_phase>=0 ? fire_weight(st) : 0.;
	vec3 color=vec3(0.);
	if (heat<1.) {
		color=battle_light(st,TIME);
		float strength=1.-smoothstep(-10.,65.,distance_from_sky);
		float t=scenery_seconds<0. ? TIME : scenery_seconds;
		color+=sunbeams(st,span.x/span.y,t,terrain==3)*strength;
	}
	if (heat>0.) color=mix(color,fire_scenery(st,TIME),heat);
	if (rain_strength>0.) color=storm_light(color,st,TIME);
	if (book_light.z!=0. || east_wind.x>0. || kindle_light>0.) color=event_light(color,st);
	// 双方军名、兵力在焦点两翼的漫反射区。保持窗口缩放时读数下的明度稳定。
	vec2 hud = (st-0.5)*span/min(1.,span.x/(1280./3.));
	float extent=abs(hud.x)*(1.-.18*clamp(hud.y/100.,-1.,1.));
	float wings=smoothstep(34.,126.,extent);
	float row=smoothstep(-8.,8.,distance_from_sky);
	float limit=dot(color,vec3(.2126,.7152,.0722));
	vec3 shade=color / (1.0+3.9*limit);
	color=mix(color,shade,row*wings);
	COLOR=vec4(film_color(color),1.);
}
