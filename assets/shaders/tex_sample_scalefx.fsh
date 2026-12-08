// ScaleFX, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// ScaleFX by Sp00kyFox, from libretro's slang-shaders (MIT license, below), with its five passes folded into
// one: each fragment works the earlier passes out again for the texels it needs. All edge levels (up to 6, for
// shallow slopes), so it follows edges 3 texels out and works the earlier passes out for about 120 texels: much
// heavier than ScaleFX (level 3). The defaults of the original: threshold 0.5, filter AA and filter corners on. Each
// texel becomes 3x3 subpixels, each one a copy of a nearby texel, so no new colors appear.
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

#define SFX_B(x) ((x) > 0.5)

// The tags' corners (1), horizontal edges (2), vertical edges (4) and orientation (8), as 0/1 per corner.
vec4 sfxField(vec4 tags, float bit) {
	return mod(floor(tags / bit), 2.0);
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
// Texels (c), pass 0 metrics (m), pass 1 strengths (s) and pass 2 tags (t), named by offset from the texel uv
// is in, as letters (g = 0).
#define SFX_T(x, y) texFetch(base + vec2(x, y))
vec4 cad=SFX_T(-6.0,-3.0);
vec4 cae=SFX_T(-6.0,-2.0);
vec4 caf=SFX_T(-6.0,-1.0);
vec4 cag=SFX_T(-6.0,0.0);
vec4 cah=SFX_T(-6.0,1.0);
vec4 cbd=SFX_T(-5.0,-3.0);
vec4 cbe=SFX_T(-5.0,-2.0);
vec4 cbf=SFX_T(-5.0,-1.0);
vec4 cbg=SFX_T(-5.0,0.0);
vec4 cbh=SFX_T(-5.0,1.0);
vec4 cbi=SFX_T(-5.0,2.0);
vec4 ccd=SFX_T(-4.0,-3.0);
vec4 cce=SFX_T(-4.0,-2.0);
vec4 ccf=SFX_T(-4.0,-1.0);
vec4 ccg=SFX_T(-4.0,0.0);
vec4 cch=SFX_T(-4.0,1.0);
vec4 cci=SFX_T(-4.0,2.0);
vec4 cda=SFX_T(-3.0,-6.0);
vec4 cdb=SFX_T(-3.0,-5.0);
vec4 cdc=SFX_T(-3.0,-4.0);
vec4 cdd=SFX_T(-3.0,-3.0);
vec4 cde=SFX_T(-3.0,-2.0);
vec4 cdf=SFX_T(-3.0,-1.0);
vec4 cdg=SFX_T(-3.0,0.0);
vec4 cdh=SFX_T(-3.0,1.0);
vec4 cdi=SFX_T(-3.0,2.0);
vec4 cdj=SFX_T(-3.0,3.0);
vec4 cdk=SFX_T(-3.0,4.0);
vec4 cea=SFX_T(-2.0,-6.0);
vec4 ceb=SFX_T(-2.0,-5.0);
vec4 cec=SFX_T(-2.0,-4.0);
vec4 ced=SFX_T(-2.0,-3.0);
vec4 cee=SFX_T(-2.0,-2.0);
vec4 cef=SFX_T(-2.0,-1.0);
vec4 ceg=SFX_T(-2.0,0.0);
vec4 ceh=SFX_T(-2.0,1.0);
vec4 cei=SFX_T(-2.0,2.0);
vec4 cej=SFX_T(-2.0,3.0);
vec4 cek=SFX_T(-2.0,4.0);
vec4 cel=SFX_T(-2.0,5.0);
vec4 cfa=SFX_T(-1.0,-6.0);
vec4 cfb=SFX_T(-1.0,-5.0);
vec4 cfc=SFX_T(-1.0,-4.0);
vec4 cfd=SFX_T(-1.0,-3.0);
vec4 cfe=SFX_T(-1.0,-2.0);
vec4 cff=SFX_T(-1.0,-1.0);
vec4 cfg=SFX_T(-1.0,0.0);
vec4 cfh=SFX_T(-1.0,1.0);
vec4 cfi=SFX_T(-1.0,2.0);
vec4 cfj=SFX_T(-1.0,3.0);
vec4 cfk=SFX_T(-1.0,4.0);
vec4 cfl=SFX_T(-1.0,5.0);
vec4 cga=SFX_T(0.0,-6.0);
vec4 cgb=SFX_T(0.0,-5.0);
vec4 cgc=SFX_T(0.0,-4.0);
vec4 cgd=SFX_T(0.0,-3.0);
vec4 cge=SFX_T(0.0,-2.0);
vec4 cgf=SFX_T(0.0,-1.0);
vec4 cgg=SFX_T(0.0,0.0);
vec4 cgh=SFX_T(0.0,1.0);
vec4 cgi=SFX_T(0.0,2.0);
vec4 cgj=SFX_T(0.0,3.0);
vec4 cgk=SFX_T(0.0,4.0);
vec4 cgl=SFX_T(0.0,5.0);
vec4 cha=SFX_T(1.0,-6.0);
vec4 chb=SFX_T(1.0,-5.0);
vec4 chc=SFX_T(1.0,-4.0);
vec4 chd=SFX_T(1.0,-3.0);
vec4 che=SFX_T(1.0,-2.0);
vec4 chf=SFX_T(1.0,-1.0);
vec4 chg=SFX_T(1.0,0.0);
vec4 chh=SFX_T(1.0,1.0);
vec4 chi=SFX_T(1.0,2.0);
vec4 chj=SFX_T(1.0,3.0);
vec4 chk=SFX_T(1.0,4.0);
vec4 chl=SFX_T(1.0,5.0);
vec4 cia=SFX_T(2.0,-6.0);
vec4 cib=SFX_T(2.0,-5.0);
vec4 cic=SFX_T(2.0,-4.0);
vec4 cid=SFX_T(2.0,-3.0);
vec4 cie=SFX_T(2.0,-2.0);
vec4 cif=SFX_T(2.0,-1.0);
vec4 cig=SFX_T(2.0,0.0);
vec4 cih=SFX_T(2.0,1.0);
vec4 cii=SFX_T(2.0,2.0);
vec4 cij=SFX_T(2.0,3.0);
vec4 cik=SFX_T(2.0,4.0);
vec4 cil=SFX_T(2.0,5.0);
vec4 cjb=SFX_T(3.0,-5.0);
vec4 cjc=SFX_T(3.0,-4.0);
vec4 cjd=SFX_T(3.0,-3.0);
vec4 cje=SFX_T(3.0,-2.0);
vec4 cjf=SFX_T(3.0,-1.0);
vec4 cjg=SFX_T(3.0,0.0);
vec4 cjh=SFX_T(3.0,1.0);
vec4 cji=SFX_T(3.0,2.0);
vec4 cjj=SFX_T(3.0,3.0);
vec4 cjk=SFX_T(3.0,4.0);
vec4 cjl=SFX_T(3.0,5.0);
vec4 ckd=SFX_T(4.0,-3.0);
vec4 cke=SFX_T(4.0,-2.0);
vec4 ckf=SFX_T(4.0,-1.0);
vec4 ckg=SFX_T(4.0,0.0);
vec4 ckh=SFX_T(4.0,1.0);
vec4 cki=SFX_T(4.0,2.0);
vec4 cld=SFX_T(5.0,-3.0);
vec4 cle=SFX_T(5.0,-2.0);
vec4 clf=SFX_T(5.0,-1.0);
vec4 clg=SFX_T(5.0,0.0);
vec4 clh=SFX_T(5.0,1.0);
vec4 cli=SFX_T(5.0,2.0);
vec4 cme=SFX_T(6.0,-2.0);
vec4 cmf=SFX_T(6.0,-1.0);
vec4 cmg=SFX_T(6.0,0.0);
vec4 cmh=SFX_T(6.0,1.0);
vec4 cmi=SFX_T(6.0,2.0);
vec4 mbe=sfxMetric(cbe,cad,cbd,ccd,cce);
vec4 mbf=sfxMetric(cbf,cae,cbe,cce,ccf);
vec4 mbg=sfxMetric(cbg,caf,cbf,ccf,ccg);
vec4 mbh=sfxMetric(cbh,cag,cbg,ccg,cch);
vec4 mbi=sfxMetric(cbi,cah,cbh,cch,cci);
vec4 mce=sfxMetric(cce,cbd,ccd,cdd,cde);
vec4 mcf=sfxMetric(ccf,cbe,cce,cde,cdf);
vec4 mcg=sfxMetric(ccg,cbf,ccf,cdf,cdg);
vec4 mch=sfxMetric(cch,cbg,ccg,cdg,cdh);
vec4 mci=sfxMetric(cci,cbh,cch,cdh,cdi);
vec4 mde=sfxMetric(cde,ccd,cdd,ced,cee);
vec4 mdf=sfxMetric(cdf,cce,cde,cee,cef);
vec4 mdg=sfxMetric(cdg,ccf,cdf,cef,ceg);
vec4 mdh=sfxMetric(cdh,ccg,cdg,ceg,ceh);
vec4 mdi=sfxMetric(cdi,cch,cdh,ceh,cei);
vec4 meb=sfxMetric(ceb,cda,cea,cfa,cfb);
vec4 mec=sfxMetric(cec,cdb,ceb,cfb,cfc);
vec4 med=sfxMetric(ced,cdc,cec,cfc,cfd);
vec4 mee=sfxMetric(cee,cdd,ced,cfd,cfe);
vec4 mef=sfxMetric(cef,cde,cee,cfe,cff);
vec4 meg=sfxMetric(ceg,cdf,cef,cff,cfg);
vec4 meh=sfxMetric(ceh,cdg,ceg,cfg,cfh);
vec4 mei=sfxMetric(cei,cdh,ceh,cfh,cfi);
vec4 mej=sfxMetric(cej,cdi,cei,cfi,cfj);
vec4 mek=sfxMetric(cek,cdj,cej,cfj,cfk);
vec4 mel=sfxMetric(cel,cdk,cek,cfk,cfl);
vec4 mfb=sfxMetric(cfb,cea,cfa,cga,cgb);
vec4 mfc=sfxMetric(cfc,ceb,cfb,cgb,cgc);
vec4 mfd=sfxMetric(cfd,cec,cfc,cgc,cgd);
vec4 mfe=sfxMetric(cfe,ced,cfd,cgd,cge);
vec4 mff=sfxMetric(cff,cee,cfe,cge,cgf);
vec4 mfg=sfxMetric(cfg,cef,cff,cgf,cgg);
vec4 mfh=sfxMetric(cfh,ceg,cfg,cgg,cgh);
vec4 mfi=sfxMetric(cfi,ceh,cfh,cgh,cgi);
vec4 mfj=sfxMetric(cfj,cei,cfi,cgi,cgj);
vec4 mfk=sfxMetric(cfk,cej,cfj,cgj,cgk);
vec4 mfl=sfxMetric(cfl,cek,cfk,cgk,cgl);
vec4 mgb=sfxMetric(cgb,cfa,cga,cha,chb);
vec4 mgc=sfxMetric(cgc,cfb,cgb,chb,chc);
vec4 mgd=sfxMetric(cgd,cfc,cgc,chc,chd);
vec4 mge=sfxMetric(cge,cfd,cgd,chd,che);
vec4 mgf=sfxMetric(cgf,cfe,cge,che,chf);
vec4 mgg=sfxMetric(cgg,cff,cgf,chf,chg);
vec4 mgh=sfxMetric(cgh,cfg,cgg,chg,chh);
vec4 mgi=sfxMetric(cgi,cfh,cgh,chh,chi);
vec4 mgj=sfxMetric(cgj,cfi,cgi,chi,chj);
vec4 mgk=sfxMetric(cgk,cfj,cgj,chj,chk);
vec4 mgl=sfxMetric(cgl,cfk,cgk,chk,chl);
vec4 mhb=sfxMetric(chb,cga,cha,cia,cib);
vec4 mhc=sfxMetric(chc,cgb,chb,cib,cic);
vec4 mhd=sfxMetric(chd,cgc,chc,cic,cid);
vec4 mhe=sfxMetric(che,cgd,chd,cid,cie);
vec4 mhf=sfxMetric(chf,cge,che,cie,cif);
vec4 mhg=sfxMetric(chg,cgf,chf,cif,cig);
vec4 mhh=sfxMetric(chh,cgg,chg,cig,cih);
vec4 mhi=sfxMetric(chi,cgh,chh,cih,cii);
vec4 mhj=sfxMetric(chj,cgi,chi,cii,cij);
vec4 mhk=sfxMetric(chk,cgj,chj,cij,cik);
vec4 mhl=sfxMetric(chl,cgk,chk,cik,cil);
vec4 mic=sfxMetric(cic,chb,cib,cjb,cjc);
vec4 mid=sfxMetric(cid,chc,cic,cjc,cjd);
vec4 mie=sfxMetric(cie,chd,cid,cjd,cje);
vec4 mif=sfxMetric(cif,che,cie,cje,cjf);
vec4 mig=sfxMetric(cig,chf,cif,cjf,cjg);
vec4 mih=sfxMetric(cih,chg,cig,cjg,cjh);
vec4 mii=sfxMetric(cii,chh,cih,cjh,cji);
vec4 mij=sfxMetric(cij,chi,cii,cji,cjj);
vec4 mik=sfxMetric(cik,chj,cij,cjj,cjk);
vec4 mil=sfxMetric(cil,chk,cik,cjk,cjl);
vec4 mje=sfxMetric(cje,cid,cjd,ckd,cke);
vec4 mjf=sfxMetric(cjf,cie,cje,cke,ckf);
vec4 mjg=sfxMetric(cjg,cif,cjf,ckf,ckg);
vec4 mjh=sfxMetric(cjh,cig,cjg,ckg,ckh);
vec4 mji=sfxMetric(cji,cih,cjh,ckh,cki);
vec4 mke=sfxMetric(cke,cjd,ckd,cld,cle);
vec4 mkf=sfxMetric(ckf,cje,cke,cle,clf);
vec4 mkg=sfxMetric(ckg,cjf,ckf,clf,clg);
vec4 mkh=sfxMetric(ckh,cjg,ckg,clg,clh);
vec4 mki=sfxMetric(cki,cjh,ckh,clh,cli);
vec4 mlf=sfxMetric(clf,cke,cle,cme,cmf);
vec4 mlg=sfxMetric(clg,ckf,clf,cmf,cmg);
vec4 mlh=sfxMetric(clh,ckg,clg,cmg,cmh);
vec4 mli=sfxMetric(cli,ckh,clh,cmh,cmi);
vec4 scf=sfxStrength(mbe,mce,mbf,mcf,mdf,mbg,mcg,mdg);
vec4 scg=sfxStrength(mbf,mcf,mbg,mcg,mdg,mbh,mch,mdh);
vec4 sch=sfxStrength(mbg,mcg,mbh,mch,mdh,mbi,mci,mdi);
vec4 sdf=sfxStrength(mce,mde,mcf,mdf,mef,mcg,mdg,meg);
vec4 sdg=sfxStrength(mcf,mdf,mcg,mdg,meg,mch,mdh,meh);
vec4 sdh=sfxStrength(mcg,mdg,mch,mdh,meh,mci,mdi,mei);
vec4 sef=sfxStrength(mde,mee,mdf,mef,mff,mdg,meg,mfg);
vec4 seg=sfxStrength(mdf,mef,mdg,meg,mfg,mdh,meh,mfh);
vec4 seh=sfxStrength(mdg,meg,mdh,meh,mfh,mdi,mei,mfi);
vec4 sfc=sfxStrength(meb,mfb,mec,mfc,mgc,med,mfd,mgd);
vec4 sfd=sfxStrength(mec,mfc,med,mfd,mgd,mee,mfe,mge);
vec4 sfe=sfxStrength(med,mfd,mee,mfe,mge,mef,mff,mgf);
vec4 sff=sfxStrength(mee,mfe,mef,mff,mgf,meg,mfg,mgg);
vec4 sfg=sfxStrength(mef,mff,meg,mfg,mgg,meh,mfh,mgh);
vec4 sfh=sfxStrength(meg,mfg,meh,mfh,mgh,mei,mfi,mgi);
vec4 sfi=sfxStrength(meh,mfh,mei,mfi,mgi,mej,mfj,mgj);
vec4 sfj=sfxStrength(mei,mfi,mej,mfj,mgj,mek,mfk,mgk);
vec4 sfk=sfxStrength(mej,mfj,mek,mfk,mgk,mel,mfl,mgl);
vec4 sgc=sfxStrength(mfb,mgb,mfc,mgc,mhc,mfd,mgd,mhd);
vec4 sgd=sfxStrength(mfc,mgc,mfd,mgd,mhd,mfe,mge,mhe);
vec4 sge=sfxStrength(mfd,mgd,mfe,mge,mhe,mff,mgf,mhf);
vec4 sgf=sfxStrength(mfe,mge,mff,mgf,mhf,mfg,mgg,mhg);
vec4 sgg=sfxStrength(mff,mgf,mfg,mgg,mhg,mfh,mgh,mhh);
vec4 sgh=sfxStrength(mfg,mgg,mfh,mgh,mhh,mfi,mgi,mhi);
vec4 sgi=sfxStrength(mfh,mgh,mfi,mgi,mhi,mfj,mgj,mhj);
vec4 sgj=sfxStrength(mfi,mgi,mfj,mgj,mhj,mfk,mgk,mhk);
vec4 sgk=sfxStrength(mfj,mgj,mfk,mgk,mhk,mfl,mgl,mhl);
vec4 shc=sfxStrength(mgb,mhb,mgc,mhc,mic,mgd,mhd,mid);
vec4 shd=sfxStrength(mgc,mhc,mgd,mhd,mid,mge,mhe,mie);
vec4 she=sfxStrength(mgd,mhd,mge,mhe,mie,mgf,mhf,mif);
vec4 shf=sfxStrength(mge,mhe,mgf,mhf,mif,mgg,mhg,mig);
vec4 shg=sfxStrength(mgf,mhf,mgg,mhg,mig,mgh,mhh,mih);
vec4 shh=sfxStrength(mgg,mhg,mgh,mhh,mih,mgi,mhi,mii);
vec4 shi=sfxStrength(mgh,mhh,mgi,mhi,mii,mgj,mhj,mij);
vec4 shj=sfxStrength(mgi,mhi,mgj,mhj,mij,mgk,mhk,mik);
vec4 shk=sfxStrength(mgj,mhj,mgk,mhk,mik,mgl,mhl,mil);
vec4 sif=sfxStrength(mhe,mie,mhf,mif,mjf,mhg,mig,mjg);
vec4 sig=sfxStrength(mhf,mif,mhg,mig,mjg,mhh,mih,mjh);
vec4 sih=sfxStrength(mhg,mig,mhh,mih,mjh,mhi,mii,mji);
vec4 sjf=sfxStrength(mie,mje,mif,mjf,mkf,mig,mjg,mkg);
vec4 sjg=sfxStrength(mif,mjf,mig,mjg,mkg,mih,mjh,mkh);
vec4 sjh=sfxStrength(mig,mjg,mih,mjh,mkh,mii,mji,mki);
vec4 skf=sfxStrength(mje,mke,mjf,mkf,mlf,mjg,mkg,mlg);
vec4 skg=sfxStrength(mjf,mkf,mjg,mkg,mlg,mjh,mkh,mlh);
vec4 skh=sfxStrength(mjg,mkg,mjh,mkh,mlh,mji,mki,mli);
vec4 tgg=sfxTags(mff,mgf,mfg,mgg,mhg,mfh,mgh,mhh,sff,sgf,shf,sfg,sgg,shg,sfh,sgh,shh);
vec4 tfg=sfxTags(mef,mff,meg,mfg,mgg,meh,mfh,mgh,sef,sff,sgf,seg,sfg,sgg,seh,sfh,sgh);
vec4 teg=sfxTags(mdf,mef,mdg,meg,mfg,mdh,meh,mfh,sdf,sef,sff,sdg,seg,sfg,sdh,seh,sfh);
vec4 tdg=sfxTags(mcf,mdf,mcg,mdg,meg,mch,mdh,meh,scf,sdf,sef,scg,sdg,seg,sch,sdh,seh);
vec4 thg=sfxTags(mgf,mhf,mgg,mhg,mig,mgh,mhh,mih,sgf,shf,sif,sgg,shg,sig,sgh,shh,sih);
vec4 tig=sfxTags(mhf,mif,mhg,mig,mjg,mhh,mih,mjh,shf,sif,sjf,shg,sig,sjg,shh,sih,sjh);
vec4 tjg=sfxTags(mif,mjf,mig,mjg,mkg,mih,mjh,mkh,sif,sjf,skf,sig,sjg,skg,sih,sjh,skh);
vec4 tgf=sfxTags(mfe,mge,mff,mgf,mhf,mfg,mgg,mhg,sfe,sge,she,sff,sgf,shf,sfg,sgg,shg);
vec4 tge=sfxTags(mfd,mgd,mfe,mge,mhe,mff,mgf,mhf,sfd,sgd,shd,sfe,sge,she,sff,sgf,shf);
vec4 tgd=sfxTags(mfc,mgc,mfd,mgd,mhd,mfe,mge,mhe,sfc,sgc,shc,sfd,sgd,shd,sfe,sge,she);
vec4 tgh=sfxTags(mfg,mgg,mfh,mgh,mhh,mfi,mgi,mhi,sfg,sgg,shg,sfh,sgh,shh,sfi,sgi,shi);
vec4 tgi=sfxTags(mfh,mgh,mfi,mgi,mhi,mfj,mgj,mhj,sfh,sgh,shh,sfi,sgi,shi,sfj,sgj,shj);
vec4 tgj=sfxTags(mfi,mgi,mfj,mgj,mhj,mfk,mgk,mhk,sfi,sgi,shi,sfj,sgj,shj,sfk,sgk,shk);

	// Pass 3: corners (c), horizontal (h) and vertical (v) edges, orientation (o) of the texels on the cross.
vec4 Ec=sfxField(tgg,1.0),Eh=sfxField(tgg,2.0),Ev=sfxField(tgg,4.0),Eo=sfxField(tgg,8.0);
vec4 Dc=sfxField(tfg,1.0),Dh=sfxField(tfg,2.0),Dv=sfxField(tfg,4.0),Do=sfxField(tfg,8.0);
vec4 D0c=sfxField(teg,1.0),D0h=sfxField(teg,2.0),D0v=sfxField(teg,4.0),D0o=sfxField(teg,8.0);
vec4 D1c=sfxField(tdg,1.0),D1h=sfxField(tdg,2.0),D1v=sfxField(tdg,4.0),D1o=sfxField(tdg,8.0);
vec4 Fc=sfxField(thg,1.0),Fh=sfxField(thg,2.0),Fv=sfxField(thg,4.0),Fo=sfxField(thg,8.0);
vec4 F0c=sfxField(tig,1.0),F0h=sfxField(tig,2.0),F0v=sfxField(tig,4.0),F0o=sfxField(tig,8.0);
vec4 F1c=sfxField(tjg,1.0),F1h=sfxField(tjg,2.0),F1v=sfxField(tjg,4.0),F1o=sfxField(tjg,8.0);
vec4 Bc=sfxField(tgf,1.0),Bh=sfxField(tgf,2.0),Bv=sfxField(tgf,4.0),Bo=sfxField(tgf,8.0);
vec4 B0c=sfxField(tge,1.0),B0h=sfxField(tge,2.0),B0v=sfxField(tge,4.0),B0o=sfxField(tge,8.0);
vec4 B1c=sfxField(tgd,1.0),B1h=sfxField(tgd,2.0),B1v=sfxField(tgd,4.0),B1o=sfxField(tgd,8.0);
vec4 Hc=sfxField(tgh,1.0),Hh=sfxField(tgh,2.0),Hv=sfxField(tgh,4.0),Ho=sfxField(tgh,8.0);
vec4 H0c=sfxField(tgi,1.0),H0h=sfxField(tgi,2.0),H0v=sfxField(tgi,4.0),H0o=sfxField(tgi,8.0);
vec4 H1c=sfxField(tgj,1.0),H1h=sfxField(tgj,2.0),H1v=sfxField(tgj,4.0),H1o=sfxField(tgj,8.0);
	// lvl1 corners (hori, vert)
	bool lvl1x = SFX_B(Ec.x) && (SFX_B(Dc.z) || SFX_B(Bc.z) || true);
	bool lvl1y = SFX_B(Ec.y) && (SFX_B(Fc.w) || SFX_B(Bc.w) || true);
	bool lvl1z = SFX_B(Ec.z) && (SFX_B(Fc.x) || SFX_B(Hc.x) || true);
	bool lvl1w = SFX_B(Ec.w) && (SFX_B(Dc.y) || SFX_B(Hc.y) || true);

	// lvl2 sfxMid (left, right / up, down)
	bool lvl2x_x = (SFX_B(Ec.x) && SFX_B(Eh.y)) && SFX_B(Dc.z), lvl2x_y = (SFX_B(Ec.y) && SFX_B(Eh.x)) && SFX_B(Fc.w);
	bool lvl2y_x = (SFX_B(Ec.y) && SFX_B(Ev.z)) && SFX_B(Bc.w), lvl2y_y = (SFX_B(Ec.z) && SFX_B(Ev.y)) && SFX_B(Hc.x);
	bool lvl2z_x = (SFX_B(Ec.w) && SFX_B(Eh.z)) && SFX_B(Dc.y), lvl2z_y = (SFX_B(Ec.z) && SFX_B(Eh.w)) && SFX_B(Fc.x);
	bool lvl2w_x = (SFX_B(Ec.x) && SFX_B(Ev.w)) && SFX_B(Bc.z), lvl2w_y = (SFX_B(Ec.w) && SFX_B(Ev.x)) && SFX_B(Hc.y);

	// lvl3 corners (hori, vert)
	bool lvl3x_x = lvl2x_y && (SFX_B(Dh.y) && SFX_B(Dh.x)) && SFX_B(Fh.z), lvl3x_y = lvl2w_y && (SFX_B(Bv.w) && SFX_B(Bv.x)) && SFX_B(Hv.z);
	bool lvl3y_x = lvl2x_x && (SFX_B(Fh.x) && SFX_B(Fh.y)) && SFX_B(Dh.w), lvl3y_y = lvl2y_y && (SFX_B(Bv.z) && SFX_B(Bv.y)) && SFX_B(Hv.w);
	bool lvl3z_x = lvl2z_x && (SFX_B(Fh.w) && SFX_B(Fh.z)) && SFX_B(Dh.x), lvl3z_y = lvl2y_x && (SFX_B(Hv.y) && SFX_B(Hv.z)) && SFX_B(Bv.x);
	bool lvl3w_x = lvl2z_y && (SFX_B(Dh.z) && SFX_B(Dh.w)) && SFX_B(Fh.y), lvl3w_y = lvl2w_x && (SFX_B(Hv.x) && SFX_B(Hv.w)) && SFX_B(Bv.y);

	// lvl4 corners (hori, vert)
	bool lvl4x_x = (SFX_B(Dc.x) && SFX_B(Dh.y) && SFX_B(Eh.x) && SFX_B(Eh.y) && SFX_B(Fh.x) && SFX_B(Fh.y)) && (SFX_B(D0c.z) && SFX_B(D0h.w)), lvl4x_y = (SFX_B(Bc.x) && SFX_B(Bv.w) && SFX_B(Ev.x) && SFX_B(Ev.w) && SFX_B(Hv.x) && SFX_B(Hv.w)) && (SFX_B(B0c.z) && SFX_B(B0v.y));
	bool lvl4y_x = (SFX_B(Fc.y) && SFX_B(Fh.x) && SFX_B(Eh.y) && SFX_B(Eh.x) && SFX_B(Dh.y) && SFX_B(Dh.x)) && (SFX_B(F0c.w) && SFX_B(F0h.z)), lvl4y_y = (SFX_B(Bc.y) && SFX_B(Bv.z) && SFX_B(Ev.y) && SFX_B(Ev.z) && SFX_B(Hv.y) && SFX_B(Hv.z)) && (SFX_B(B0c.w) && SFX_B(B0v.x));
	bool lvl4z_x = (SFX_B(Fc.z) && SFX_B(Fh.w) && SFX_B(Eh.z) && SFX_B(Eh.w) && SFX_B(Dh.z) && SFX_B(Dh.w)) && (SFX_B(F0c.x) && SFX_B(F0h.y)), lvl4z_y = (SFX_B(Hc.z) && SFX_B(Hv.y) && SFX_B(Ev.z) && SFX_B(Ev.y) && SFX_B(Bv.z) && SFX_B(Bv.y)) && (SFX_B(H0c.x) && SFX_B(H0v.w));
	bool lvl4w_x = (SFX_B(Dc.w) && SFX_B(Dh.z) && SFX_B(Eh.w) && SFX_B(Eh.z) && SFX_B(Fh.w) && SFX_B(Fh.z)) && (SFX_B(D0c.y) && SFX_B(D0h.x)), lvl4w_y = (SFX_B(Hc.w) && SFX_B(Hv.x) && SFX_B(Ev.w) && SFX_B(Ev.x) && SFX_B(Bv.w) && SFX_B(Bv.x)) && (SFX_B(H0c.y) && SFX_B(H0v.z));

	// lvl5 sfxMid (left, right / up, down)
	bool lvl5x_x = lvl4x_x && (SFX_B(F0h.x) && SFX_B(F0h.y)) && (SFX_B(D1h.z) && SFX_B(D1h.w)), lvl5x_y = lvl4y_x && (SFX_B(D0h.y) && SFX_B(D0h.x)) && (SFX_B(F1h.w) && SFX_B(F1h.z));
	bool lvl5y_x = lvl4y_y && (SFX_B(H0v.y) && SFX_B(H0v.z)) && (SFX_B(B1v.w) && SFX_B(B1v.x)), lvl5y_y = lvl4z_y && (SFX_B(B0v.z) && SFX_B(B0v.y)) && (SFX_B(H1v.x) && SFX_B(H1v.w));
	bool lvl5z_x = lvl4w_x && (SFX_B(F0h.w) && SFX_B(F0h.z)) && (SFX_B(D1h.y) && SFX_B(D1h.x)), lvl5z_y = lvl4z_x && (SFX_B(D0h.z) && SFX_B(D0h.w)) && (SFX_B(F1h.x) && SFX_B(F1h.y));
	bool lvl5w_x = lvl4x_y && (SFX_B(H0v.x) && SFX_B(H0v.w)) && (SFX_B(B1v.z) && SFX_B(B1v.y)), lvl5w_y = lvl4w_y && (SFX_B(B0v.w) && SFX_B(B0v.x)) && (SFX_B(H1v.y) && SFX_B(H1v.z));

	// lvl6 corners (hori, vert)
	bool lvl6x_x = lvl5x_y && (SFX_B(D1h.y) && SFX_B(D1h.x)), lvl6x_y = lvl5w_y && (SFX_B(B1v.w) && SFX_B(B1v.x));
	bool lvl6y_x = lvl5x_x && (SFX_B(F1h.x) && SFX_B(F1h.y)), lvl6y_y = lvl5y_y && (SFX_B(B1v.z) && SFX_B(B1v.y));
	bool lvl6z_x = lvl5z_x && (SFX_B(F1h.w) && SFX_B(F1h.z)), lvl6z_y = lvl5y_x && (SFX_B(H1v.y) && SFX_B(H1v.z));
	bool lvl6w_x = lvl5z_y && (SFX_B(D1h.z) && SFX_B(D1h.w)), lvl6w_y = lvl5w_x && (SFX_B(H1v.x) && SFX_B(H1v.w));

	
	// subpixels - 0 = E, 1 = D, 2 = D0, 3 = F, 4 = F0, 5 = B, 6 = B0, 7 = H, 8 = H0

	vec4 sfxCrn;
	sfxCrn.x = (lvl1x && SFX_B(Eo.x) || lvl3x_x && SFX_B(Eo.y) || lvl4x_x && SFX_B(Do.x) || lvl6x_x && SFX_B(Fo.y)) ? 5.0 : (lvl1x || lvl3x_y && !SFX_B(Eo.w) || lvl4x_y && !SFX_B(Bo.x) || lvl6x_y && !SFX_B(Ho.w)) ? 1.0 : lvl3x_x ? 3.0 : lvl3x_y ? 7.0 : lvl4x_x ? 2.0 : lvl4x_y ? 6.0 : lvl6x_x ? 4.0 : lvl6x_y ? 8.0 : 0.0;
	sfxCrn.y = (lvl1y && SFX_B(Eo.y) || lvl3y_x && SFX_B(Eo.x) || lvl4y_x && SFX_B(Fo.y) || lvl6y_x && SFX_B(Do.x)) ? 5.0 : (lvl1y || lvl3y_y && !SFX_B(Eo.z) || lvl4y_y && !SFX_B(Bo.y) || lvl6y_y && !SFX_B(Ho.z)) ? 3.0 : lvl3y_x ? 1.0 : lvl3y_y ? 7.0 : lvl4y_x ? 4.0 : lvl4y_y ? 6.0 : lvl6y_x ? 2.0 : lvl6y_y ? 8.0 : 0.0;
	sfxCrn.z = (lvl1z && SFX_B(Eo.z) || lvl3z_x && SFX_B(Eo.w) || lvl4z_x && SFX_B(Fo.z) || lvl6z_x && SFX_B(Do.w)) ? 7.0 : (lvl1z || lvl3z_y && !SFX_B(Eo.y) || lvl4z_y && !SFX_B(Ho.z) || lvl6z_y && !SFX_B(Bo.y)) ? 3.0 : lvl3z_x ? 1.0 : lvl3z_y ? 5.0 : lvl4z_x ? 4.0 : lvl4z_y ? 8.0 : lvl6z_x ? 2.0 : lvl6z_y ? 6.0 : 0.0;
	sfxCrn.w = (lvl1w && SFX_B(Eo.w) || lvl3w_x && SFX_B(Eo.z) || lvl4w_x && SFX_B(Do.w) || lvl6w_x && SFX_B(Fo.z)) ? 7.0 : (lvl1w || lvl3w_y && !SFX_B(Eo.x) || lvl4w_y && !SFX_B(Ho.w) || lvl6w_y && !SFX_B(Bo.x)) ? 1.0 : lvl3w_x ? 3.0 : lvl3w_y ? 5.0 : lvl4w_x ? 2.0 : lvl4w_y ? 8.0 : lvl6w_x ? 4.0 : lvl6w_y ? 6.0 : 0.0;

	vec4 sfxMid;
	sfxMid.x = (lvl2x_x &&  SFX_B(Eo.x) || lvl2x_y &&  SFX_B(Eo.y) || lvl5x_x &&  SFX_B(Do.x) || lvl5x_y &&  SFX_B(Fo.y)) ? 5.0 : lvl2x_x ? 1.0 : lvl2x_y ? 3.0 : lvl5x_x ? 2.0 : lvl5x_y ? 4.0 : (SFX_B(Ec.x) && SFX_B(Dc.z) && SFX_B(Ec.y) && SFX_B(Fc.w)) ? ( SFX_B(Eo.x) ?  SFX_B(Eo.y) ? 5.0 : 3.0 : 1.0) : 0.0;
	sfxMid.y = (lvl2y_x && !SFX_B(Eo.y) || lvl2y_y && !SFX_B(Eo.z) || lvl5y_x && !SFX_B(Bo.y) || lvl5y_y && !SFX_B(Ho.z)) ? 3.0 : lvl2y_x ? 5.0 : lvl2y_y ? 7.0 : lvl5y_x ? 6.0 : lvl5y_y ? 8.0 : (SFX_B(Ec.y) && SFX_B(Bc.w) && SFX_B(Ec.z) && SFX_B(Hc.x)) ? (!SFX_B(Eo.y) ? !SFX_B(Eo.z) ? 3.0 : 7.0 : 5.0) : 0.0;
	sfxMid.z = (lvl2z_x &&  SFX_B(Eo.w) || lvl2z_y &&  SFX_B(Eo.z) || lvl5z_x &&  SFX_B(Do.w) || lvl5z_y &&  SFX_B(Fo.z)) ? 7.0 : lvl2z_x ? 1.0 : lvl2z_y ? 3.0 : lvl5z_x ? 2.0 : lvl5z_y ? 4.0 : (SFX_B(Ec.z) && SFX_B(Fc.x) && SFX_B(Ec.w) && SFX_B(Dc.y)) ? ( SFX_B(Eo.z) ?  SFX_B(Eo.w) ? 7.0 : 1.0 : 3.0) : 0.0;
	sfxMid.w = (lvl2w_x && !SFX_B(Eo.x) || lvl2w_y && !SFX_B(Eo.w) || lvl5w_x && !SFX_B(Bo.x) || lvl5w_y && !SFX_B(Ho.w)) ? 1.0 : lvl2w_x ? 5.0 : lvl2w_y ? 7.0 : lvl5w_x ? 6.0 : lvl5w_y ? 8.0 : (SFX_B(Ec.w) && SFX_B(Hc.y) && SFX_B(Ec.x) && SFX_B(Bc.z)) ? (!SFX_B(Eo.w) ? !SFX_B(Eo.x) ? 1.0 : 5.0 : 7.0) : 0.0;


		// Pass 4: the subpixel of the 3x3 grid uv is in, and the texel it copies.
	highp vec2 fp = floor(3.0 * (tc - base));
	float sp = fp.y == 0.0 ? (fp.x == 0.0 ? sfxCrn.x : fp.x == 1.0 ? sfxMid.x : sfxCrn.y) : (fp.y == 1.0 ? (fp.x == 0.0 ? sfxMid.w : fp.x == 1.0 ? 0.0 : sfxMid.y) : (fp.x == 0.0 ? sfxCrn.w : fp.x == 1.0 ? sfxMid.z : sfxCrn.z));
	// 0 = E, 1 = D, 2 = D0, 3 = F, 4 = F0, 5 = B, 6 = B0, 7 = H, 8 = H0
	return sp == 1.0 ? cfg : sp == 2.0 ? ceg : sp == 3.0 ? chg : sp == 4.0 ? cig : sp == 5.0 ? cgf : sp == 6.0 ? cge : sp == 7.0 ? cgh : sp == 8.0 ? cgi : cgg;
}
