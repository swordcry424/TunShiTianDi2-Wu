// 卡带 $E5D0 的 05 号火场。原图三套色板在 $E489 中每 16 帧轮换。
// 远火、近景遮挡、地表反射分层。火纹只读原图，不变形。
uniform sampler2D fire_strip : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fire_hills : source_color, filter_nearest, repeat_disable;
uniform int fire_phase = -1;

// 原卡只轮换色号。对原图的三个覆盖率通道重新取色，包含同一轮廓生成的缩图。
vec4 fire_color(vec4 mask) {
	vec3 weight = fire_phase == 1 ? mask.brg : (fire_phase == 2 ? mask.gbr : mask.rgb);
	vec3 color = weight.r * vec3(201.,35.,11.) + weight.g * vec3(255.,103.,20.)
		+ weight.b * vec3(255.,223.,102.);
	return vec4(color / 255., mask.a);
}
uniform bool fire_hdr = true;
uniform bool bowang_fire = false;
uniform float fire_origin = .5;
uniform bool fire_flanks = false;
uniform float kindle_light = 0.;
uniform vec3 book_light = vec3(0.);
uniform float fire_progress = 0.;
uniform float rain_strength = 0.;
uniform float cloud_glint = 0.;

// 在完整的原景与火场之间过渡。远火先亮，地表和两角余光稍后跟上。
float fire_weight(vec2 st) {
	float distance_x=fire_flanks ? 1.-2.*abs(st.x-.5) : abs(st.x-fire_origin)/max(fire_origin,1.-fire_origin);
	float depth=smoothstep(horizon,215.,st.y*span.y);
	float delay=mix(.46*distance_x,.35+.17*distance_x,depth);
	float amount=smoothstep(delay,delay+.48,fire_progress);
	return amount*(1.-rain_strength*mix(.14,.53,depth));
}

// 在原景与火场混合后补入入射光。云影扫过原来的木板和水面，不重画火焰或水纹。
vec3 event_light(vec3 color, vec2 st) {
	vec2 p=(st-vec2(.5,0.))*span;
	float z=max(0.,p.y-horizon);
	float light=dot(color,vec3(.24,.64,.12));
	float far=1.-smoothstep(0.,186.,z);
	float gain=fire_hdr ? 1. : .65;
	if (east_wind.x>0.) {
		float x=st.x-east_wind.y-.16*st.y;
		float pass=falloff(vec2(x/.16,z/155.));
		vec3 sky=color*vec3(.23,.56,.83);
		sky+=vec3(.012,.057,.104)*(.46+.54*far);
		sky+=vec3(.43,.78,.91)*gain*(.06+.91*light)*pass;
		color=mix(color,sky,east_wind.x);
	}
	if (book_light.z!=0.) {
		float halo=falloff((p-book_light.xy)/vec2(30.,24.));
		vec3 key=book_light.z<0. ? vec3(.11,.66,1.) : vec3(1.,.68,.18);
		color+=key*halo*abs(book_light.z)*gain*(.22+light);
	}
	if (kindle_light>0.) {
		float dist=fire_flanks ? .5-abs(st.x-.5) : abs(st.x-fire_origin);
		float direct=falloff(vec2(dist/.24,z/84.));
		if (on_deck) color*=mix(vec3(1.),vec3(1.,.61,.38),kindle_light*far);
		color+=vec3(1.,.26,.044)*kindle_light*(.16+light)*(.18*far+direct)*gain;
	}
	return color;
}

// 六甲天书的乌云沿用战场全景和原有云层。冷光只照景物，保留阵位与文字的可读性。
vec3 storm_light(vec3 color, vec2 st, float t) {
	vec2 g=(st-vec2(.5,0.))*span-vec2(0.,horizon);
	vec2 sheet=vec2(textureSize(panorama,0));
	vec3 sky=g.y<0. ? detail_at(g+vec2(.5*sheet.x,horizon),sheet,t) : reflected_light(g,t,sheet);
	float rim=dot(sky,vec3(.22,.68,.10));
	float far=1.-smoothstep(-6.,118.,g.y);
	float lum=dot(color,vec3(.22,.68,.10));
	vec3 overcast=mix(color,vec3(lum),.46)*vec3(.41,.58,.84);
	overcast+=vec3(.009,.039,.086)*far*(.36+.91*rim);
	overcast*=mix(.52,1.,smoothstep(-24.,-5.,g.y));
	// 雨中仍在燃烧的亮部保留暖色，第二页才逐渐退去。
	overcast=mix(overcast,color,.52*smoothstep(.12,.68,color.r-color.b));
	vec3 gleam=vec3(.30,.53,.78)*(.07+.46*lum)*(.31+rim)*(.25+.75*far);
	return mix(color,overcast,rain_strength)+gleam*cloud_glint;
}

vec3 fire_scenery(vec2 st, float tick) {
	vec2 sheet=vec2(textureSize(panorama,0));
	vec2 p=(st-vec2(.5,0.))*span;
	vec2 q=vec2(p.x+sheet.x*.5,p.y);
	float z=p.y-horizon;
	float tm=scenery_seconds<0. ? tick:scenery_seconds;
	bool river=terrain==3;
	bool trees=terrain==2;
	bool fort=terrain==4 || terrain==5 || terrain==6;
	float x=p.x;
	// 采样原景找光路。深色树干、草坡和远山会挡住来自火场的光。
	float col=mirror_column(q.x,sheet.x);
	vec3 bank=textureLod(panorama,vec2(col,horizon-7.)/sheet,3.).rgb;
	float visibility=smoothstep(.08,.56,dot(bank,vec3(.23,.66,.11)));
	float sun=falloff(vec2((x+44.)/53.,0.));
	float edge=smoothstep(.25,.53,abs(st.x-.5));
	float flicker=.95+.05*sin(tm*5.2);
	float ambient=(.24+.63*visibility+.38*sun)*flicker;
	// 透过原全景轮廓的光，和远处火线一起投向近处。
	float axis=(x-z*.49)/(1.+max(0.,z)*.004);
	float shaft=falloff(vec2((axis+44.)/36.,0.))+.54*falloff(vec2((axis-101.)/26.,0.));
	float base_y=river?23.:(fort?(terrain==6?30.:25.):horizon+1.);
	float scale=river?.57:(trees?.85:.83);
	if (bowang_fire) {
		// 火根落到林地交界的后方，保留原图完整的 24 行与色板轮换。
		base_y=horizon+2.;
		scale=1.;
	}
	float u=mod(x/scale+128.,256.);
	float v=24.+(p.y-base_y)/scale;
	// 横向跨原图边缘连续滤光，纵向留半个 mip 纹素，避免串入相邻色板。
	vec3 light=fire_color(textureLod(fire_strip,vec2(u,clamp(v,4.,20.))/vec2(256.,24.),3.)).rgb;
	vec3 flame=linear_color(light);
	vec3 backdrop_color=vec3(0.);
	// 远景采样一直覆盖到地表混合结束，避免最后几行和黑色混合。
	float blend=on_deck?step(0.,z):smoothstep(-4.,6.,z);
	if (blend<1.) {
		vec3 raw=detail_at(q,sheet,tick);
		vec3 source=linear_color(raw);
		float brightness=dot(raw,vec3(.22,.68,.10));
		float night=1.-smoothstep(1.,base_y*.86,p.y);
		vec3 sky;
		if (trees) {
			// 原有林冠与树干守住前景，火在其后。
			sky=source*vec3(.68,.32,.24)+vec3(.017,.003,.007);
		} else {
			// 陆战沿用各自的城楼、旌旗和山体。赤壁水线上仍保留原来的远山。
			vec3 skyline=raw;
			if (river) {
				vec3 hills=textureLod(fire_hills,vec2(col,clamp(p.y+9.,.5,35.5))/sheet,0.).rgb;
				skyline=mix(hills,raw,.18);
			}
			float y=dot(skyline,vec3(.21,.68,.11));
			float peak=smoothstep(.44,.59,y);
			vec3 dusk=mix(vec3(.046,.024,.082),vec3(.97,.26,.063),1.-night);
			sky=mix(vec3(.008,.006,.024)+skyline*vec3(.09,.039,.054),dusk*pow(y,1.3),peak);
			sky+=vec3(.29,.077,.013)*sun*peak+vec3(.98,.56,.16)*smoothstep(.84,1.,y)*.89;
		}
		float rim=falloff(vec2(0.,(p.y-base_y+5.)/12.));
		sky+=vec3(.136,.02,.006)*rim*rim*ambient;
		vec4 fire=fire_color(texelFetch(fire_strip,ivec2(int(u),int(clamp(v,0.,23.))),0));
		// 先在原帧内部衰减火根，避免最后一行与地面直接相切。
		float amount=fire.a*step(0.,v)*(1.-smoothstep(17.,24.,v));
		vec3 blaze=linear_color(fire.rgb)*vec3(.94,.69,.52);
		// 远景中最亮的部分透过火光，近处留给船、树干和草叶。
		vec3 hot=sky+flame*vec3(1.,.29,.08)*rim*(fire_hdr?.32:.18);
		hot=mix(hot,blaze*ambient*vec3(.94,.65,.48)+hot*.17,amount*(trees?.94:.86));
		vec3 front=source;
		float cover;
		if (river) {
			// 赤壁仍使用原水面及浪纹帧。火光的倒影受水面明度和浪头遮挡。
			cover=smoothstep(18.5,22.8,p.y+1.45*brightness);
			vec3 surf=source*vec3(.019,.22,.40);
			float depth=clamp((p.y-20.)/15.,0.,1.);
			vec3 reflected=fire_color(textureLod(fire_strip,vec2(u,clamp(22.-depth*20.,2.,22.))/vec2(256.,24.),2.)).rgb;
			float glint=(.09+.89*shaft)*smoothstep(.29,.89,brightness);
			front=mix(surf,surf*vec3(.24,.20,.13)+linear_color(reflected)*vec3(1.5,.95,.31)*ambient,glint*(1.-depth*.87));
			front+=vec3(.075,.011,.001)*pow(1.-depth,3.);
		} else if (trees) {
			// 保留原图中树干与草丛的遮挡关系，火光从林间透出。
			float trunk=smoothstep(.015,.105,raw.r-raw.g);
			float leaves=smoothstep(.12,.24,raw.g-raw.r);
			cover=max(.87*trunk,.58*leaves)*smoothstep(-18.,-7.,z);
			cover=max(cover,smoothstep(-7.,2.,z+2.-4.*brightness));
			sky+=vec3(.39,.061,.008)*brightness*rim*ambient;
			hot=mix(sky,blaze,amount*(bowang_fire?1.:.87));
			hot+=flame*vec3(.19,.043,.008)*rim;
			front=source*vec3(.85,.21,.14)+vec3(.012,.003,.008);
			front+=vec3(.52,.083,.007)*brightness*rim*ambient;
		} else if (fort) {
			// 旗楼、垛口与栅栏取原景明暗挡火，城墙砖面朝火的一侧受光。
			float stone=1.-smoothstep(.33,.56,brightness);
			float flag=smoothstep(.16,.37,raw.r-raw.g);
			cover=max(.66*stone,.54*flag);
			cover=max(cover,smoothstep(base_y-6.,base_y,p.y+2.-4.*brightness));
			front=source*vec3(.57,.14,.12)+vec3(.013,.003,.008);
			front+=vec3(.64,.115,.012)*brightness*rim*(.32+.67*ambient);
		} else {
			cover=smoothstep(-10.,1.,z+3.-6.*brightness);
			front=source*vec3(.46,.10,.10)+vec3(.012,.003,.009);
			front+=vec3(.59,.094,.012)*brightness*rim*(.34+.67*ambient);
		}
		backdrop_color=mix(hot,front,cover);
		if (fire_hdr)backdrop_color+=flame*vec3(.22,.078,.015)*rim*ambient*(1.-.82*cover);
		backdrop_color*=1.-.39*edge;
	}
	if (blend>0.) {
		// 仍用本场全景的地面、透视与焦距，保留冷色暗部以分开军名与人物。
		float depth=max(0.,z);
		vec3 base=floor_at(vec2(x,z),sheet);
		float lum=dot(base,vec3(.23,.65,.12));
		float fall=exp2(-depth*.037);
		float center=falloff(vec2((x+5.)/123.,(z-51.)/121.));
		vec3 reflected=reflected_light(vec2(x,z),tick,sheet);
		vec3 lit=ground_light(vec2(x,z),tick,base,reflected);
		float gate=smoothstep(.12,.82,dot(reflected,vec3(.22,.68,.1)));
		// 火光按当前帧的亮度投到原地表，保留原纹理、接触暗部和甲板木色。
		vec3 cool=on_deck?vec3(.56,.29,.26):(fort?vec3(.19,.135,.17):vec3(.38,.093,.14));
		vec3 ground=lit*cool*(.45+.69*center);
		ground+=vec3(.013,.004,.011)*(.35+.73*center);
		float flux=dot(flame,vec3(.68,.27,.05));
		float bounce=(.74+.38*flux)*(.51+.49*center)*exp2(-depth*.008);
		bounce*=fort?.66:(on_deck?.78:1.);
		ground+=vec3(1.,.12,.031)*(.072+.51*lum)*bounce*flicker;
		vec3 warm=vec3(1.,.185,.035);
		// 斜射的亮部随原全景明暗衰减。水岸、山地与林下各自保留原有暗部色温。
		ground+=warm*(.03+lum*.28)*shaft*(.52+.6*gate)*exp2(-depth*.012)*flicker;
		ground+=warm*(.017+lum*.17)*fall*(.31+.80*ambient);
		ground+=sunbeams(st,span.x/span.y,tm,river)*vec3(.89,.39,.14)*(1.-smoothstep(-12.,89.,z));
		ground+=vec3(.089,.011,.0005)*edge*(1.-.64*cloud_cover(vec2(x,z),tick))*fall;
		ground*=1.-.44*smoothstep(117.,214.,z);
		ground*=1.-.43*edge;
		if (fire_hdr)ground+=flame*vec3(.21,.064,.018)*exp2(-depth*.126)*(.34+.79*shaft);
		backdrop_color=mix(backdrop_color,ground,blend);
	}
	// 最近的火线只出现在画面两角，取原图最靠近镜头的一段。按景深软化，
	// 以本帧明度照亮附近地表，军名和左下角头像均在取景范围以外。
	float side=(.5-abs(st.x-.5))*min(span.x,427.);
	float foot=240.-p.y;
	if (!bowang_fire && foot<92. && side<83.) {
		float near_scale=st.x<.5 ? 2.78:2.14;
		vec2 sample_pos=vec2((st.x<.5?48.:31.)+side/near_scale,24.-(foot+6.)/near_scale);
		vec2 plate_size=vec2(256.,24.);
		vec2 src=vec2(sample_pos.x,clamp(sample_pos.y,2.,22.))/plate_size;
		float focal=1.-smoothstep(1.,45.,side);
		vec4 raw=fire_color(textureLod(fire_strip,src,dof*.49));
		vec4 soft=fire_color(textureLod(fire_strip,src,2.3));
		vec3 heat=vec3(.26,.033,.004)*falloff(vec2(side/33.,foot/41.));
		heat*=1.-smoothstep(59.,81.,side);
		heat*=1.-smoothstep(63.,91.,foot);
		backdrop_color+=heat*(.78+.47*soft.r);
		float opacity=focal*smoothstep(0.,2.,sample_pos.y);
		vec3 ink=mix(raw.rgb,soft.rgb,.1)*vec3(1.,.48,.11);
		backdrop_color=mix(backdrop_color,ink,raw.a*opacity*.79);
	}
	return backdrop_color;
}
