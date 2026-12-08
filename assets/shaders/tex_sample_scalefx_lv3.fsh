// ScaleFX (level 3), as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// ScaleFX by Sp00kyFox, from libretro's slang-shaders (MIT license, below), with its five passes folded into
// one: each fragment works the earlier passes out again for the texels it needs. Edge levels up to 3 (the full
// one goes to level 6, for shallower slopes), so it only needs the tags of the texel and its 4 neighbours. The defaults of the original: threshold 0.5, filter AA and filter corners on. Each texel
// becomes 3x3 subpixels, each one a copy of a nearby texel, so no new colors appear.
//
// Copyright (c) 2016 Sp00kyFox - ScaleFX@web.de
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without
// limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
// Software, and to permit persons to whom the Software is furnished to do so, subject to the following
// conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions
// of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED
// TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
// THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
// CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
// DEALINGS IN THE SOFTWARE.

// Pass 0: color distance (http://www.compuphase.com/cmetric.htm), on premultiplied colors, and at least the
// difference in alpha so transparent and black stay apart.
float sfxDist(vec4 a, vec4 b) {
	float r = 0.5 * (a.r + b.r);
	vec3 d = a.rgb - b.rgb;
	vec3 c = vec3(2.0 + r, 4.0, 3.0 - r);
	return max(sqrt(dot(c * d, d)) / 3.0, abs(a.a - b.a));
}

// Distances to the texels up-left, up, up-right and right.
vec4 sfxMetric(vec4 e, vec4 a, vec4 b, vec4 c, vec4 f) {
	return vec4(sfxDist(e, a), sfxDist(e, b), sfxDist(e, c), sfxDist(e, f));
}

// Pass 1: corner strength.
float sfxStr(float d, vec2 a, vec2 b) {
	float diff = a.x - a.y;
	float wght1 = max(0.5 - d, 0.0) / 0.5;
	float wght2 = clamp((1.0 - d) + (min(a.x, b.x) + a.x > min(a.y, b.y) + a.y ? diff : -diff), 0.0, 1.0);
	return (wght1 * wght2) * (a.x * a.y);
}

// Metrics of the texels A B, D E F, G H I around one.
vec4 sfxStrength(vec4 A, vec4 B, vec4 D, vec4 E, vec4 F, vec4 G, vec4 H, vec4 I) {
	return vec4(sfxStr(D.z, vec2(D.w, E.y), vec2(A.w, D.y)), sfxStr(F.x, vec2(E.w, E.y), vec2(B.w, F.y)),
		sfxStr(H.z, vec2(E.w, H.y), vec2(H.w, I.y)), sfxStr(H.x, vec2(D.w, H.y), vec2(G.w, G.y)));
}

// Pass 2.
#define SFX_LE(x, y) (vec4(1.0, 1.0, 1.0, 1.0) - step(y, x))
#define SFX_GE(x, y) (vec4(1.0, 1.0, 1.0, 1.0) - step(x, y))
#define SFX_LEQ(x, y) step(x, y)

vec4 sfxDom(vec3 x, vec3 y, vec3 z, vec3 w) {
	return 2.0 * vec4(x.y, y.y, z.y, w.y) - (vec4(x.x, y.x, z.x, w.x) + vec4(x.z, y.z, z.z, w.z));
}

float sfxClear(vec2 crn, vec2 a, vec2 b) {
	return (crn.x >= max(min(a.x, a.y), min(b.x, b.y))) && (crn.y >= max(min(a.x, b.y), min(b.x, a.y))) ? 1.0 : 0.0;
}

vec4 sfxJunction(vec4 jD) {
	vec4 zero4 = vec4(0.0, 0.0, 0.0, 0.0);
	return min(SFX_GE(jD, zero4) * (SFX_LEQ(jD.yzwx, zero4) * SFX_LEQ(jD.wxyz, zero4) + SFX_GE(jD + jD.zwxy, jD.yzwx + jD.wxyz)), 1.0);
}

float sfxGE1(float x, float y) {
	return x > y ? 1.0 : 0.0;
}

// Metrics (A..I) and strengths (As..Is) around a texel, to its tags: corners + 2 horizontal edges + 4 vertical
// edges + 8 orientation, each a 0/1 per corner.
vec4 sfxTags(vec4 A, vec4 B, vec4 D, vec4 E, vec4 F, vec4 G, vec4 H, vec4 I,
		vec4 As, vec4 Bs, vec4 Cs, vec4 Ds, vec4 Es, vec4 Fs, vec4 Gs, vec4 Hs, vec4 Is) {
	vec4 jSx = vec4(As.z, Bs.w, Es.x, Ds.y), jDx = sfxDom(As.yzw, Bs.zwx, Es.wxy, Ds.xyz);
	vec4 jSy = vec4(Bs.z, Cs.w, Fs.x, Es.y), jDy = sfxDom(Bs.yzw, Cs.zwx, Fs.wxy, Es.xyz);
	vec4 jSz = vec4(Es.z, Fs.w, Is.x, Hs.y), jDz = sfxDom(Es.yzw, Fs.zwx, Is.wxy, Hs.xyz);
	vec4 jSw = vec4(Ds.z, Es.w, Hs.x, Gs.y), jDw = sfxDom(Ds.yzw, Es.zwx, Hs.wxy, Gs.xyz);
	vec4 jx = sfxJunction(jDx), jy = sfxJunction(jDy), jz = sfxJunction(jDz), jw = sfxJunction(jDw);

	vec4 res;
	res.x = min(jx.z + (1.0 - jx.y) * (1.0 - jx.w) * sfxGE1(jSx.z, 0.0) * (jx.x + sfxGE1(jSx.x + jSx.z, jSx.y + jSx.w)), 1.0);
	res.y = min(jy.w + (1.0 - jy.z) * (1.0 - jy.x) * sfxGE1(jSy.w, 0.0) * (jy.y + sfxGE1(jSy.y + jSy.w, jSy.x + jSy.z)), 1.0);
	res.z = min(jz.x + (1.0 - jz.w) * (1.0 - jz.y) * sfxGE1(jSz.x, 0.0) * (jz.z + sfxGE1(jSz.x + jSz.z, jSz.y + jSz.w)), 1.0);
	res.w = min(jw.y + (1.0 - jw.x) * (1.0 - jw.z) * sfxGE1(jSw.y, 0.0) * (jw.w + sfxGE1(jSw.y + jSw.w, jSw.x + jSw.z)), 1.0);
	res = min(res * (vec4(jx.z, jy.w, jz.x, jw.y) + (vec4(1.0, 1.0, 1.0, 1.0) - res.wxyz * res.yzwx)), 1.0);

	vec4 clr;
	clr.x = sfxClear(vec2(D.z, E.x), vec2(D.w, E.y), vec2(A.w, D.y));
	clr.y = sfxClear(vec2(F.x, E.z), vec2(E.w, E.y), vec2(B.w, F.y));
	clr.z = sfxClear(vec2(H.z, I.x), vec2(E.w, H.y), vec2(H.w, I.y));
	clr.w = sfxClear(vec2(H.x, G.z), vec2(D.w, H.y), vec2(G.w, G.y));

	vec4 h = vec4(min(D.w, A.w), min(E.w, B.w), min(E.w, H.w), min(D.w, G.w));
	vec4 v = vec4(min(E.y, D.y), min(E.y, F.y), min(H.y, I.y), min(H.y, G.y));
	vec4 orien = SFX_GE(h + vec4(D.w, E.w, E.w, D.w), v + vec4(E.y, E.y, H.y, H.y));
	vec4 hori = SFX_LE(h, v) * clr;
	vec4 vert = SFX_GE(h, v) * clr;
	return res + 2.0 * hori + 4.0 * vert + 8.0 * orien;
}

bool sfxBit(float tags, float bit) {
	return mod(floor(tags / bit), 2.0) > 0.5;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
#define SFX_T(x, y) texFetch(base + vec2(x, y))
vec4 cab=SFX_T(-4.0,-3.0);
vec4 cac=SFX_T(-4.0,-2.0);
vec4 cad=SFX_T(-4.0,-1.0);
vec4 cae=SFX_T(-4.0,0.0);
vec4 caf=SFX_T(-4.0,1.0);
vec4 cba=SFX_T(-3.0,-4.0);
vec4 cbb=SFX_T(-3.0,-3.0);
vec4 cbc=SFX_T(-3.0,-2.0);
vec4 cbd=SFX_T(-3.0,-1.0);
vec4 cbe=SFX_T(-3.0,0.0);
vec4 cbf=SFX_T(-3.0,1.0);
vec4 cbg=SFX_T(-3.0,2.0);
vec4 cca=SFX_T(-2.0,-4.0);
vec4 ccb=SFX_T(-2.0,-3.0);
vec4 ccc=SFX_T(-2.0,-2.0);
vec4 ccd=SFX_T(-2.0,-1.0);
vec4 cce=SFX_T(-2.0,0.0);
vec4 ccf=SFX_T(-2.0,1.0);
vec4 ccg=SFX_T(-2.0,2.0);
vec4 cch=SFX_T(-2.0,3.0);
vec4 cda=SFX_T(-1.0,-4.0);
vec4 cdb=SFX_T(-1.0,-3.0);
vec4 cdc=SFX_T(-1.0,-2.0);
vec4 cdd=SFX_T(-1.0,-1.0);
vec4 cde=SFX_T(-1.0,0.0);
vec4 cdf=SFX_T(-1.0,1.0);
vec4 cdg=SFX_T(-1.0,2.0);
vec4 cdh=SFX_T(-1.0,3.0);
vec4 cea=SFX_T(0.0,-4.0);
vec4 ceb=SFX_T(0.0,-3.0);
vec4 cec=SFX_T(0.0,-2.0);
vec4 ced=SFX_T(0.0,-1.0);
vec4 cee=SFX_T(0.0,0.0);
vec4 cef=SFX_T(0.0,1.0);
vec4 ceg=SFX_T(0.0,2.0);
vec4 ceh=SFX_T(0.0,3.0);
vec4 cfa=SFX_T(1.0,-4.0);
vec4 cfb=SFX_T(1.0,-3.0);
vec4 cfc=SFX_T(1.0,-2.0);
vec4 cfd=SFX_T(1.0,-1.0);
vec4 cfe=SFX_T(1.0,0.0);
vec4 cff=SFX_T(1.0,1.0);
vec4 cfg=SFX_T(1.0,2.0);
vec4 cfh=SFX_T(1.0,3.0);
vec4 cga=SFX_T(2.0,-4.0);
vec4 cgb=SFX_T(2.0,-3.0);
vec4 cgc=SFX_T(2.0,-2.0);
vec4 cgd=SFX_T(2.0,-1.0);
vec4 cge=SFX_T(2.0,0.0);
vec4 cgf=SFX_T(2.0,1.0);
vec4 cgg=SFX_T(2.0,2.0);
vec4 cgh=SFX_T(2.0,3.0);
vec4 chb=SFX_T(3.0,-3.0);
vec4 chc=SFX_T(3.0,-2.0);
vec4 chd=SFX_T(3.0,-1.0);
vec4 che=SFX_T(3.0,0.0);
vec4 chf=SFX_T(3.0,1.0);
vec4 chg=SFX_T(3.0,2.0);
vec4 chh=SFX_T(3.0,3.0);
vec4 cic=SFX_T(4.0,-2.0);
vec4 cid=SFX_T(4.0,-1.0);
vec4 cie=SFX_T(4.0,0.0);
vec4 cif=SFX_T(4.0,1.0);
vec4 cig=SFX_T(4.0,2.0);
vec4 mbc=sfxMetric(cbc,cab,cbb,ccb,ccc);
vec4 mbd=sfxMetric(cbd,cac,cbc,ccc,ccd);
vec4 mbe=sfxMetric(cbe,cad,cbd,ccd,cce);
vec4 mbf=sfxMetric(cbf,cae,cbe,cce,ccf);
vec4 mbg=sfxMetric(cbg,caf,cbf,ccf,ccg);
vec4 mcb=sfxMetric(ccb,cba,cca,cda,cdb);
vec4 mcc=sfxMetric(ccc,cbb,ccb,cdb,cdc);
vec4 mcd=sfxMetric(ccd,cbc,ccc,cdc,cdd);
vec4 mce=sfxMetric(cce,cbd,ccd,cdd,cde);
vec4 mcf=sfxMetric(ccf,cbe,cce,cde,cdf);
vec4 mcg=sfxMetric(ccg,cbf,ccf,cdf,cdg);
vec4 mch=sfxMetric(cch,cbg,ccg,cdg,cdh);
vec4 mdb=sfxMetric(cdb,cca,cda,cea,ceb);
vec4 mdc=sfxMetric(cdc,ccb,cdb,ceb,cec);
vec4 mdd=sfxMetric(cdd,ccc,cdc,cec,ced);
vec4 mde=sfxMetric(cde,ccd,cdd,ced,cee);
vec4 mdf=sfxMetric(cdf,cce,cde,cee,cef);
vec4 mdg=sfxMetric(cdg,ccf,cdf,cef,ceg);
vec4 mdh=sfxMetric(cdh,ccg,cdg,ceg,ceh);
vec4 meb=sfxMetric(ceb,cda,cea,cfa,cfb);
vec4 mec=sfxMetric(cec,cdb,ceb,cfb,cfc);
vec4 med=sfxMetric(ced,cdc,cec,cfc,cfd);
vec4 mee=sfxMetric(cee,cdd,ced,cfd,cfe);
vec4 mef=sfxMetric(cef,cde,cee,cfe,cff);
vec4 meg=sfxMetric(ceg,cdf,cef,cff,cfg);
vec4 meh=sfxMetric(ceh,cdg,ceg,cfg,cfh);
vec4 mfb=sfxMetric(cfb,cea,cfa,cga,cgb);
vec4 mfc=sfxMetric(cfc,ceb,cfb,cgb,cgc);
vec4 mfd=sfxMetric(cfd,cec,cfc,cgc,cgd);
vec4 mfe=sfxMetric(cfe,ced,cfd,cgd,cge);
vec4 mff=sfxMetric(cff,cee,cfe,cge,cgf);
vec4 mfg=sfxMetric(cfg,cef,cff,cgf,cgg);
vec4 mfh=sfxMetric(cfh,ceg,cfg,cgg,cgh);
vec4 mgc=sfxMetric(cgc,cfb,cgb,chb,chc);
vec4 mgd=sfxMetric(cgd,cfc,cgc,chc,chd);
vec4 mge=sfxMetric(cge,cfd,cgd,chd,che);
vec4 mgf=sfxMetric(cgf,cfe,cge,che,chf);
vec4 mgg=sfxMetric(cgg,cff,cgf,chf,chg);
vec4 mgh=sfxMetric(cgh,cfg,cgg,chg,chh);
vec4 mhd=sfxMetric(chd,cgc,chc,cic,cid);
vec4 mhe=sfxMetric(che,cgd,chd,cid,cie);
vec4 mhf=sfxMetric(chf,cge,che,cie,cif);
vec4 mhg=sfxMetric(chg,cgf,chf,cif,cig);
vec4 scd=sfxStrength(mbc,mcc,mbd,mcd,mdd,mbe,mce,mde);
vec4 sce=sfxStrength(mbd,mcd,mbe,mce,mde,mbf,mcf,mdf);
vec4 scf=sfxStrength(mbe,mce,mbf,mcf,mdf,mbg,mcg,mdg);
vec4 sdc=sfxStrength(mcb,mdb,mcc,mdc,mec,mcd,mdd,med);
vec4 sdd=sfxStrength(mcc,mdc,mcd,mdd,med,mce,mde,mee);
vec4 sde=sfxStrength(mcd,mdd,mce,mde,mee,mcf,mdf,mef);
vec4 sdf=sfxStrength(mce,mde,mcf,mdf,mef,mcg,mdg,meg);
vec4 sdg=sfxStrength(mcf,mdf,mcg,mdg,meg,mch,mdh,meh);
vec4 sec=sfxStrength(mdb,meb,mdc,mec,mfc,mdd,med,mfd);
vec4 sed=sfxStrength(mdc,mec,mdd,med,mfd,mde,mee,mfe);
vec4 see=sfxStrength(mdd,med,mde,mee,mfe,mdf,mef,mff);
vec4 sef=sfxStrength(mde,mee,mdf,mef,mff,mdg,meg,mfg);
vec4 seg=sfxStrength(mdf,mef,mdg,meg,mfg,mdh,meh,mfh);
vec4 sfc=sfxStrength(meb,mfb,mec,mfc,mgc,med,mfd,mgd);
vec4 sfd=sfxStrength(mec,mfc,med,mfd,mgd,mee,mfe,mge);
vec4 sfe=sfxStrength(med,mfd,mee,mfe,mge,mef,mff,mgf);
vec4 sff=sfxStrength(mee,mfe,mef,mff,mgf,meg,mfg,mgg);
vec4 sfg=sfxStrength(mef,mff,meg,mfg,mgg,meh,mfh,mgh);
vec4 sgd=sfxStrength(mfc,mgc,mfd,mgd,mhd,mfe,mge,mhe);
vec4 sge=sfxStrength(mfd,mgd,mfe,mge,mhe,mff,mgf,mhf);
vec4 sgf=sfxStrength(mfe,mge,mff,mgf,mhf,mfg,mgg,mhg);
vec4 tee=sfxTags(mdd,med,mde,mee,mfe,mdf,mef,mff,sdd,sed,sfd,sde,see,sfe,sdf,sef,sff);
vec4 tde=sfxTags(mcd,mdd,mce,mde,mee,mcf,mdf,mef,scd,sdd,sed,sce,sde,see,scf,sdf,sef);
vec4 tfe=sfxTags(med,mfd,mee,mfe,mge,mef,mff,mgf,sed,sfd,sgd,see,sfe,sge,sef,sff,sgf);
vec4 ted=sfxTags(mdc,mec,mdd,med,mfd,mde,mee,mfe,sdc,sec,sfc,sdd,sed,sfd,sde,see,sfe);
vec4 tef=sfxTags(mde,mee,mdf,mef,mff,mdg,meg,mfg,sde,see,sfe,sdf,sef,sff,sdg,seg,sfg);

	// Pass 3, levels 1-3: corners (c), horizontal (h) and vertical (v) edges, orientation (o) of E and the texels
	// left (D), right (F), above (B) and below (H).
	vec4 tE = tee, tD = tde, tF = tfe, tB = ted, tH = tef;
	bool Ecx = sfxBit(tE.x, 1.0), Ecy = sfxBit(tE.y, 1.0), Ecz = sfxBit(tE.z, 1.0), Ecw = sfxBit(tE.w, 1.0);
	bool Ehx = sfxBit(tE.x, 2.0), Ehy = sfxBit(tE.y, 2.0), Ehz = sfxBit(tE.z, 2.0), Ehw = sfxBit(tE.w, 2.0);
	bool Evx = sfxBit(tE.x, 4.0), Evy = sfxBit(tE.y, 4.0), Evz = sfxBit(tE.z, 4.0), Evw = sfxBit(tE.w, 4.0);
	bool Eox = sfxBit(tE.x, 8.0), Eoy = sfxBit(tE.y, 8.0), Eoz = sfxBit(tE.z, 8.0), Eow = sfxBit(tE.w, 8.0);
	bool Dcy = sfxBit(tD.y, 1.0), Dcz = sfxBit(tD.z, 1.0);
	bool Dhx = sfxBit(tD.x, 2.0), Dhy = sfxBit(tD.y, 2.0), Dhz = sfxBit(tD.z, 2.0), Dhw = sfxBit(tD.w, 2.0);
	bool Fcx = sfxBit(tF.x, 1.0), Fcw = sfxBit(tF.w, 1.0);
	bool Fhx = sfxBit(tF.x, 2.0), Fhy = sfxBit(tF.y, 2.0), Fhz = sfxBit(tF.z, 2.0), Fhw = sfxBit(tF.w, 2.0);
	bool Bcz = sfxBit(tB.z, 1.0), Bcw = sfxBit(tB.w, 1.0);
	bool Bvx = sfxBit(tB.x, 4.0), Bvy = sfxBit(tB.y, 4.0), Bvz = sfxBit(tB.z, 4.0), Bvw = sfxBit(tB.w, 4.0);
	bool Hcx = sfxBit(tH.x, 1.0), Hcy = sfxBit(tH.y, 1.0);
	bool Hvx = sfxBit(tH.x, 4.0), Hvy = sfxBit(tH.y, 4.0), Hvz = sfxBit(tH.z, 4.0), Hvw = sfxBit(tH.w, 4.0);

	// lvl1 corners (filter corners on)
	bool lvl1x = Ecx, lvl1y = Ecy, lvl1z = Ecz, lvl1w = Ecw;

	// lvl2 mid (left, right / up, down)
	bool lvl2xx = Ecx && Ehy && Dcz, lvl2xy = Ecy && Ehx && Fcw;
	bool lvl2yx = Ecy && Evz && Bcw, lvl2yy = Ecz && Evy && Hcx;
	bool lvl2zx = Ecw && Ehz && Dcy, lvl2zy = Ecz && Ehw && Fcx;
	bool lvl2wx = Ecx && Evw && Bcz, lvl2wy = Ecw && Evx && Hcy;

	// lvl3 corners (hori, vert)
	bool lvl3xx = lvl2xy && Dhy && Dhx && Fhz, lvl3xy = lvl2wy && Bvw && Bvx && Hvz;
	bool lvl3yx = lvl2xx && Fhx && Fhy && Dhw, lvl3yy = lvl2yy && Bvz && Bvy && Hvw;
	bool lvl3zx = lvl2zx && Fhw && Fhz && Dhx, lvl3zy = lvl2yx && Hvy && Hvz && Bvx;
	bool lvl3wx = lvl2zy && Dhz && Dhw && Fhy, lvl3wy = lvl2wx && Hvx && Hvw && Bvy;

	// Subpixels: 0 = E, 1 = D, 3 = F, 5 = B, 7 = H.
	vec4 crn;
	crn.x = (lvl1x && Eox || lvl3xx && Eoy) ? 5.0 : (lvl1x || lvl3xy && !Eow) ? 1.0 : lvl3xx ? 3.0 : lvl3xy ? 7.0 : 0.0;
	crn.y = (lvl1y && Eoy || lvl3yx && Eox) ? 5.0 : (lvl1y || lvl3yy && !Eoz) ? 3.0 : lvl3yx ? 1.0 : lvl3yy ? 7.0 : 0.0;
	crn.z = (lvl1z && Eoz || lvl3zx && Eow) ? 7.0 : (lvl1z || lvl3zy && !Eoy) ? 3.0 : lvl3zx ? 1.0 : lvl3zy ? 5.0 : 0.0;
	crn.w = (lvl1w && Eow || lvl3wx && Eoz) ? 7.0 : (lvl1w || lvl3wy && !Eox) ? 1.0 : lvl3wx ? 3.0 : lvl3wy ? 5.0 : 0.0;

	vec4 mid;
	mid.x = (lvl2xx && Eox || lvl2xy && Eoy) ? 5.0 : lvl2xx ? 1.0 : lvl2xy ? 3.0 : (Ecx && Dcz && Ecy && Fcw) ? (Eox ? (Eoy ? 5.0 : 3.0) : 1.0) : 0.0;
	mid.y = (lvl2yx && !Eoy || lvl2yy && !Eoz) ? 3.0 : lvl2yx ? 5.0 : lvl2yy ? 7.0 : (Ecy && Bcw && Ecz && Hcx) ? (!Eoy ? (!Eoz ? 3.0 : 7.0) : 5.0) : 0.0;
	mid.z = (lvl2zx && Eow || lvl2zy && Eoz) ? 7.0 : lvl2zx ? 1.0 : lvl2zy ? 3.0 : (Ecz && Fcx && Ecw && Dcy) ? (Eoz ? (Eow ? 7.0 : 1.0) : 3.0) : 0.0;
	mid.w = (lvl2wx && !Eox || lvl2wy && !Eow) ? 1.0 : lvl2wx ? 5.0 : lvl2wy ? 7.0 : (Ecw && Hcy && Ecx && Bcz) ? (!Eow ? (!Eox ? 1.0 : 5.0) : 7.0) : 0.0;

	// Pass 4: the subpixel of the 3x3 grid uv is in, and the texel it copies.
	highp vec2 fp = floor(3.0 * (tc - base));
	float sp = fp.y == 0.0 ? (fp.x == 0.0 ? crn.x : fp.x == 1.0 ? mid.x : crn.y) : (fp.y == 1.0 ? (fp.x == 0.0 ? mid.w : fp.x == 1.0 ? 0.0 : mid.y) : (fp.x == 0.0 ? crn.w : fp.x == 1.0 ? mid.z : crn.z));
	return sp == 1.0 ? cde : sp == 3.0 ? cfe : sp == 5.0 ? ced : sp == 7.0 ? cef : cee;
}
