// Colour from the submerged bed. The outer boundary is the extent
// of the shallow sediment visible in aerials. Optical depth responds
// to the active wave elevation, inclination and fine normal map.
if (tide.a > .002) {
	float brown = q.x < -12224. ? 1. : q.x > -5456. ? .74 : .13;
	float shelf_view = clamp(view.y, .0, 1.);
	float shelf_pool = max(.0, p.y - (tide.x * 2.956 - 1.69) + .05 * dot(grad, view.xz));
	float silty = tide.g;
	vec3 fines = mix(vec3(.221, .185, .115), vec3(.108, .092, .066), brown);
	vec3 turbid = mix(vec3(.039, .092, .072), vec3(.025, .045, .033), brown);
	fines *= .47 + .52 * silty + .19 * bubbles;
	vec3 shelf_column =
	    exp(-shelf_pool * vec3(2.84, 1.71, 1.94) * (2.31 - 1.31 * shelf_view) * (.83 + .83 * brown));
	vec3 shelf_bottom = mix(turbid, fines, shelf_column);
	float shelf_light = (.59 + .49 * cloud) * (.864 + .364 * max(.0, water_sun.y)) * (1. - .686 * shadow);
	body = mix(body, shelf_bottom * shelf_light, tide.a * .883);
	refl *= mix(vec3(1.), vec3(.91, .928, .882), tide.a * (.23 + .69 * shelf_view));
}
