// Original seamless pixel tiles. Run with node blender_assets/build_pixel_tiles.mjs.
// Every stroke is snapped to texels. Paths wrap at the edge of the tile.
import { mkdirSync, writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const dir = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(dir, {recursive:true});
const uint = n => { const b=Buffer.alloc(4); b.writeUInt32BE(n); return b; };
function chunk(type, bytes) {
  const data=Buffer.concat([Buffer.from(type),bytes]);
  return Buffer.concat([uint(bytes.length),data,uint(crc32(data))]);
}
let seed=137, size, pixels, palette;
const random=()=> (seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296;
const roll=n=>Math.floor(random()*n);
const wrap=n=>(n+size*4)%size;
const sin=Math.sin, tau=Math.PI*2;
function begin(n,hex) {
  size=n; pixels=new Uint8Array(n*n);
  palette=hex.split(' ').map(x=>Buffer.from(x,'hex'));
}
function save(name) {
  const stride=3*size+1, raw=Buffer.alloc(size*stride);
  pixels.forEach((c,i)=>palette[c].copy(raw,1+Math.floor(i/size)*stride+i%size*3));
  const header=Buffer.concat([uint(size),uint(size),Buffer.from([8,2,0,0,0])]);
  writeFileSync(new URL(name+'.png',dir),Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]));
}
function dot(x,y,c){pixels[wrap(Math.floor(y))*size+wrap(Math.floor(x))]=c;}
function box(x,y,w,h,c){for(let j=0;j<h;j++)for(let i=0;i<w;i++)dot(x+i,y+j,c);}
function motif(x,y,rows,inks){
  rows.forEach((row,j)=>[...row].forEach((v,i)=>{if(v!=='.')dot(x+i,y+j,inks[+v]);}));
}
function scatter(n,width,height,colors){
  for(let i=0;i<n;i++){
    const x=roll(size),y=roll(size),c=colors[roll(colors.length)],r=1+roll(width);
    for(let j=0;j<=roll(height);j++)box(x+roll(3)-1,y+j,1+roll(r),1,c);
  }
}
// Warm cedar with heartwood bands, worn edges and knots.
begin(128,'432831 623938 7a4437 90553c a76a46 c38b5e e5b276');
for(let x=0;x<size;x++){
  const offset=sin(x*tau/64)+.7*sin(x*tau/32);
  for(let y=0;y<size;y++){
    const line=y+offset+1.2*sin(tau*x/128+sin(y*.4));
    dot(x,y,Math.round(3+.62*sin(line*.84)+.51*sin(line*.22)));
  }
}
scatter(225,22,2,[2,3,4,5]);
for(let j=0;j<10;j++)motif(roll(size),roll(size),['....444444....','..2221112222..','22113300331122','..444222444...','....55555.....'],[0,1,2,4,4,5]);
save('cedar');
// Long bark fissures with paired lit edges.
begin(128,'302731 413036 503b36 604838 76523c 916648 b8895d');
pixels.fill(3);
for(let i=0;i<205;i++){
  const y=roll(size),n=4+roll(36),width=1+roll(4),c=roll(5);
  let x=roll(size);
  for(let j=0;j<n;j++){
    if(!roll(4))x+=roll(3)-1;
    box(x,y+j,width,1,c); if(j<n*.75)dot(x+width,y+j,c+2);
  }
}
save('bark');
// Staggered stone courses with narrow shadow joints, chipped corners and moss.
begin(128,'464951 656367 807b78 918a80 a29b8b b3a998 c6bea8 d9ccb0 646b50 83845b');
for(let y=0;y<128;y+=16){
  let x=roll(25);
  const end=x+128;
  while(x<end){
    let w=20+roll(23); if(end-x-w<17)w=end-x;
    const c=3+roll(3);
    box(x,y,w,16,1);box(x+1,y,w-1,15,c);
    box(x+1,y,w-2,1,c+2);box(x+1,y+1,1,12,c+1);
    box(x+2,y+14,w-2,1,c-1);
    for(let i=0;i<11;i++)box(x+2+roll(w-10),y+1+roll(12),1+roll(7),1,c+roll(3)-1);
    for(let i=0;i<3;i++)box(x,y+i,roll(4-i)+1,1,1);
    if(!roll(3))motif(x+3,y+12,['..1.....','011..1..','00011011','..0000..'],[8,9]);
    if(!roll(3))motif(x+w-9,y,['...0..','..01..','..0...','.01...','0..0..'],[2,5]);
    x+=w;
  }
}
save('slate');
// Faceted granite, pale edges and sparse lichen.
begin(128,'464758 535665 656774 76777b 898883 9d998c b3ac95 cbc0a2');
pixels.fill(3);
for(let i=0;i<125;i++){
  let x=roll(128),y=roll(128),w=4+roll(32),h=2+roll(12),c=1+roll(5);
  for(let j=0;j<h;j++){
    box(x+Math.floor(j*.6),y+j,w,1,j===0?c+1:c);
    w=Math.max(w+roll(5)-2,1);
  }
}
scatter(150,8,2,[2,3,4,5,6]);
save('granite');
// Small cloud-shaped tufts, exposed roots, wild flowers and blades.
begin(256,'304c41 405d43 4d6b45 617946 74884d 91a258 b4b969 ded58b f6e7bb c39348');
for(let y=0;y<size;y++)for(let x=0;x<size;x++){
  const u=x*tau/256,v=y*tau/256;
  dot(x,y,Math.round(3.25+.72*sin(u*3+sin(v*5))+.72*sin(v*4-sin(3*u))+.48*sin(7*u+10*v+sin(v*4))));
}
scatter(1800,9,3,[2,3,3,4,4,5]);
for(let i=0;i<610;i++){
  const c=roll(4);
  motif(roll(size),roll(size),['..2...','1.2.2.','.111..','..00..'],[c,c+1,c+3]);
}
for(let i=0;i<23;i++){
  let x=roll(size),y=roll(size);
  for(let j=0;j<3;j++)motif(x+roll(12),y+roll(9),['.1.','121','.0.','00.'],[1,7+roll(2),9]);
}
save('meadow');
begin(128,'69564c 846954 957858 a18663 b09671 c7ad82 e1c69a');
pixels.fill(4); scatter(480,17,4,[2,3,3,4,5]);
for(let i=0;i<100;i++)motif(roll(size),roll(size),['.11.','1222','.00.'],[1,6,3]);
save('earth');
// Dyed fabric and fired clay use value palettes tinted in the shader.
begin(128,'77788a 9695a3 b4b4be cdcbd0 dedbd6 eee9db fff7dc');
for(let x=0;x<128;x++)for(let y=0;y<128;y++){
  const p=tau*x/128+.035*sin(tau*y/64);
  dot(x,y,Math.round(3.65+.9*sin(5*p)+.6*sin(8*p)+.39*sin(12*p)));
}
scatter(300,4,2,[2,3,4,5]);save('weave');
begin(128,'616474 777e8b 949ca2 a7b0b0 bcc2bd d2d5c6 ece5cb');
pixels.fill(4);scatter(430,13,3,[2,3,4,5]);save('wash');
begin(128,'242736 343746 42495a 52596a 636c77 7b8387 959c9d');
for(let y=0;y<128;y++)for(let x=0;x<128;x++){
  const i=x%16,j=y%16;
  let c=[1,2,4,5,5,4,3,2,1,2,2,2,2,2,2,2][i];
  if(j===0)c=0;else if(j===15)c++;
  if(!roll(12))c=Math.max(0,c-1);
  dot(x,y,c);
}
save('tile');

// The clearing exporter writes a white COLOR_0 and stores Col as COLOR_1.
// Bake the extended 112 x 148 vertex grid (X in [-48..62], Z in [-38..108]) as linear data without rewriting the GLB.
const {readFileSync}=await import('node:fs');
const glb=readFileSync(new URL('../assets/models/mountain_foot_clearing.glb',import.meta.url));
const length=glb.readUInt32LE(12);
const model=JSON.parse(glb.subarray(20,20+length));
const attrib=model.meshes.find(m=>m.name==='MountainFoot_ClearingTerrain').primitives[0].attributes;
const NX=112, NZ=148;
function stream(id,type){
  const a=model.accessors[id],v=model.bufferViews[a.bufferView];
  if(a.componentType!==type||a.count!==NX*NZ||v.byteStride)throw Error('Update clearing grid layout: got '+a.count);
  return 28+length+v.byteOffset+(a.byteOffset??0);
}
const points=stream(attrib.POSITION,5126), colors=stream(attrib.COLOR_1,5123);
const mask=Buffer.alloc(NZ*(NX*3+1)), occupied=new Set();
for(let i=0;i<NX*NZ;i++){
  const x=Math.round((glb.readFloatLE(points+i*12)+48)*(NX-1)/110);
  const y=Math.round((glb.readFloatLE(points+i*12+8)+38)*(NZ-1)/146);
  if(x<0||x>=NX||y<0||y>=NZ||occupied.has(y*NX+x))throw Error('Unexpected clearing vertex '+x+','+y);
  occupied.add(y*NX+x);
  for(let c=0;c<3;c++){
    const t=glb.readUInt16LE(colors+i*8+c*2)/65535;
    mask[y*(NX*3+1)+x*3+1+c]=Math.round(255*(t<.0031308?12.92*t:1.055*t**(1/2.4)-.055));
  }
}
const header=Buffer.concat([uint(NX),uint(NZ),Buffer.from([8,2,0,0,0])]);
writeFileSync(new URL('clearing_mask.png',dir),Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),chunk('IDAT',deflateSync(mask)),chunk('IEND',Buffer.alloc(0))]));
