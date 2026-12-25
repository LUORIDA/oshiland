// 从 Blender 实际求值的姿势矩阵进行正交投影和逐三角形深度遮挡。
import {spawnSync} from 'node:child_process'
import fs from 'node:fs'
import zlib from 'node:zlib'
process.chdir(import.meta.dirname)
const {tones,model,clips}=JSON.parse(fs.readFileSync('poses.json'))
const palette=Object.fromEntries(Object.entries(tones).map(([k,v])=>[k,v.split(' ').map(c=>parseInt(c,16))]))
// 直接读取已确认的原稿作材质，按三角形的静置坐标查找纹理，不能让贴图随屏幕游动。
const img=spawnSync('ffmpeg',['-v','error','-i','../mortal_05/concept.png','-f','rawvideo','-pix_fmt','rgb24','pipe:1'],{maxBuffer:6000000})
if(img.status!==0)throw Error(img.stderr.toString())
const rgb=img.stdout
function sample(x,y){
 const i=(Math.floor(y)*1536+Math.floor(x))*3
 const r=rgb[i],g=rgb[i+1],b=rgb[i+2]

 return (r<<16)|(g<<8)|b
}
const N=160,H=N*N,outline=0x201c29
// 由变形后三角形在角色面板坐标中的朝向得到平滑法线，颜色与法线共用深度测试。
function normalsOf(pts,faces){
 const list=pts.map(()=>[0,0,0])
 for(const [i,j,k] of faces){
  const p=pts[i],q=pts[j],r=pts[k]
  const ax=q[3]-p[3],ay=q[4]-p[4],az=q[5]-p[5],bx=r[3]-p[3],by=r[4]-p[4],bz=r[5]-p[5]
  const x=ay*bz-az*by,y=az*bx-ax*bz,z=ax*by-ay*bx
  const length=Math.hypot(x,y,z)||1
  for(const a of [i,j,k]){
   list[a][0]+=x/length;list[a][1]+=y/length;list[a][2]+=z/length
  }
 }
 return list.map(n=>{const l=Math.hypot(...n)||1;return n.map(c=>c/l)})
}
const blue={Hair:1,Top:1,Wrap:1,Belt:1,Pants:1,Boots:1}
const sets={blue,training:{...blue,Top:2,Wrap:0},base:{...blue,Top:0,Wrap:0,Belt:0,Pants:0,Boots:0}}
function render(pose,d,bump,wear=blue){
 const depth=new Float32Array(H).fill(-1e5),pixels=new Uint32Array(H),face=new Uint8Array(H)
 const a=Math.PI*d/4,c=Math.cos(a),s=Math.sin(a), pitch=Math.tan(23.5*Math.PI/180)
 for(const [label,[verts,faces]] of Object.entries(model)){
  const [slot,part]=label.split('.')
  if(slot==='ArmBare'?wear.Top===1:slot!=='Core'&&wear[slot.slice(0,-1)]!==Number(slot.at(-1)))continue
  const [X,Y,Z]=pose[part]
  const pts=verts.map(([x,y,z])=>{
   let u=X[0]*x+X[1]*y+X[2]*z+X[3],v=Y[0]*x+Y[1]*y+Y[2]*z+Y[3],h=Z[0]*x+Z[1]*y+Z[2]*z+Z[3]
   if(part.startsWith('Hem')){
    const weight=Math.min(1,Math.max(0,(48.2-z)/9))
    const [bx,by,bz]=pose.Hip.map(([i,j,k,t])=>x*i+y*j+z*k+t)
    u=bx+(u-bx)*weight;v=by+(v-by)*weight;h=bz+(h-bz)*weight
   }
   const side=u*c-v*s,front=-u*s-v*c
   // Godot 直立面片在俯视时已经压缩一次高度，导出只补前后深度引起的位移。
   return [80+1.54*side,144.5+1.54*(pitch*front-h),front+pitch*h,side,h,front]
  })
  const normals=normalsOf(pts,faces)
  for(const [i,j,k,m,A,B,C] of faces){
   const [x,y,z]=pts[i],[x1,y1,z1]=pts[j],[x2,y2,z2]=pts[k]
   const ax=x1-x,ay=y1-y,az=z1-z,bx=x2-x,by=y2-y,bz=z2-z
   const det=ax*by-bx*ay
   if(det>=-.000001)continue
   const nx=az*by-ay*bz,ny=ax*bz-az*bx,nz=-det
   const light=(-.48*nx-.71*ny+.51*nz)/Math.sqrt(nx*nx+ny*ny+nz*nz)
   const xmin=Math.max(0,Math.ceil(Math.min(x,x1,x2)-.5)),xmax=Math.min(N-1,Math.floor(Math.max(x,x1,x2)-.5))
   const ymin=Math.max(0,Math.ceil(Math.min(y,y1,y2)-.5)),ymax=Math.min(N-1,Math.floor(Math.max(y,y1,y2)-.5))
   for(let r=ymin;r<=ymax;r++)for(let col=xmin;col<=xmax;col++){
    const u=((col+.5-x)*by-(r+.5-y)*bx)/det,v=(ax*(r+.5-y)-ay*(col+.5-x))/det
    if(u<-.0001||v<-.0001||u+v>1.0001)continue
    const p=r*N+col,f=z+az*u+bz*v
    if(f<=depth[p])continue
    // 新短褂与素体按局部明暗分色，避免人物高处被深度补光洗白。
    const L=slot==='Top2'||slot.endsWith('0')||slot==='ArmBare'?light+.08:light+(.027*f)+(m==='skin'?.20:0)
    const level=L<-.50?0:L<-.08?1:L<.4?2:L<.92?3:4
    depth[p]=f
    face[p]=part==='Head'&&m==='skin'
    const w=1-u-v
    if(bump){
     const a=normals[i],b=normals[j],c=normals[k]
     const dx=a[0]*w+b[0]*u+c[0]*v,dy=a[1]*w+b[1]*u+c[1]*v
     const dz=Math.max(.26,a[2]*w+b[2]*u+c[2]*v)
     const gain=127/Math.hypot(dx,dy,dz)
     bump[p]=(Math.round(128+gain*dx)<<16)|(Math.round(128+gain*dy)<<8)|Math.round(128+gain*dz)
    }
    if(!A){pixels[p]=palette[m][level];continue}
    const tx=w*A[0]+u*B[0]+v*C[0]
    let ty=w*A[1]+u*B[1]+v*C[1]
    if(pose===clips.idle[12]&&part==='Head'&&m==='skin'&&ty>142&&ty<158)ty=ty<149?162:ty<152?148:163
    pixels[p]=sample(tx,ty)
   }
  }
 }
 // 小尺寸下瞳孔只有一到两格。以鼻梁为锚点修眉眼，发束和挥到脸前的手保留遮挡。
 const [hx,hy,hz]=pose.Head.map(([,j,k,t])=>-6.3*j+73.46*k+t)
 const bx=Math.round(80+1.54*(hx*c-hy*s)),by=Math.floor(144.5+1.54*(pitch*(-hx*s-hy*c)-hz))
 const blink=pose===clips.idle[12],sign=d>4?-1:1
 const pen={k:0x271e2a,b:0x543035,c:0xffcb98,i:0x64372b,w:0xffecd1}
 function eye(x,y,step){
  const lines=['..bb','bkkc','cccc',...(blink?['ckkk','cccc','cccc']:['kkkk','wkiw','cicc'])]
  lines.forEach((row,r)=>{for(let j=0;j<4;j++){
   const p=(y+r-3)*N+x+j*step
   if(face[p]&&pen[row[j]])pixels[p]=pen[row[j]]
  }})
 }
 if(!d){eye(bx-3,by,-1);eye(bx+2,by,1)}
 if(d===1||d===7)eye(bx-sign*2,by,-sign)
 if(d===2||d===6){
  eye(bx-sign*2,by+2,-sign)
  // 鼻尖沿原轮廓上移一个源像素。只移可见的突出部分，保留前方发束和手部遮挡。
  for(let k=1;k>=-1;k--){
   const tip=(by+4)*N+bx+k*sign
   const up=tip-N
   if(!face[tip]||pixels[tip+sign]||pixels[tip+N]||!face[tip-sign])continue
   if(!face[up-sign]||pixels[up+sign]||(pixels[up]&&!face[up]))break
   pixels[up]=pixels[tip]
   pixels[tip]=0
   face[up]=1
   face[tip]=0
   if(bump){bump[up]=bump[tip];bump[tip]=0x8080ff}
   break
  }
  // 侧脸鼻底和嘴角各留一格暖阴影。只在可见的面部皮肤上着色。
  for(const [row,color] of [[4,0xe6a174],[6,0x995342]]){
   const p=(by+row)*N+bx
   for(let k=1;k>=-2;k--){
    const edge=p+k*sign
    if(!face[edge]||pixels[edge+sign])continue
    pixels[edge]=color
    if(row===6&&face[edge-sign])pixels[edge-sign]=0xd38b66
    break
   }
  }
 }
 const out=pixels.slice()
 for(let i=N;i<H-N;i++){
  if(!pixels[i]&&(pixels[i-1]||pixels[i+1]||pixels[i-N]||pixels[i+N]))out[i]=outline
 }
 return out
}
function png(name,w,h,px){
 const num=n=>{let b=Buffer.alloc(4);b.writeUInt32BE(n);return b}
 function block(id,bytes){
  const data=Buffer.concat([Buffer.from(id),bytes])
  return Buffer.concat([num(bytes.length),data,num(zlib.crc32(data))])
 }
 const raw=Buffer.alloc((w*4+1)*h)
 for(let j=0;j<h;j++)for(let i=0;i<w;i++){
  let rgb=px[j*w+i];if(rgb)raw.writeUInt32BE(rgb*256+255,(j*w+i)*4+j+1)
 }
 fs.writeFileSync(name,Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),block('IHDR',Buffer.concat([num(w),num(h),Buffer.from([8,6,0,0,0])])),block('IDAT',zlib.deflateSync(raw)),block('IEND',Buffer.alloc(0))]))
}
function blit(dst,w,image,x,y,scale=1){
 for(let j=0;j<N*scale;j++)for(let i=0;i<N*scale;i++){
  const p=image[Math.floor(j/scale)*N+Math.floor(i/scale)]
  if(p)dst[(j+y)*w+x+i]=p
 }
}
// 同一深度缓冲绘制所有穿戴件，按关节前后位置解决遮挡。
function board(name,rows,dirs,zoom,step){
 const w=dirs.length*step*zoom,h=rows.length*152*zoom
 const dst=new Uint32Array(w*h)
 rows.forEach(([wear,kind='idle',f=0],j)=>{
  dst.fill(j%2?0xe4d7c1:0xf1e5d1,j*w*152*zoom,(j+1)*w*152*zoom)
  dirs.forEach((d,i)=>{
   const frame=render(clips[kind][f],d,null,wear)
   blit(dst,w,frame,(i*step+step/2-80)*zoom,(j*152-4)*zoom,zoom)
  })
 })
 png(name+'.png',w,h,dst)
}
if(process.argv[2]){
 const key=process.argv[2]
 if(!Object.hasOwn(sets,key))throw Error('请选择 blue、training 或 base')
 const wear={...sets[key]}
 for(const arg of process.argv.slice(3)){
  const [slot,value]=arg.split('=')
  if(!Object.hasOwn(blue,slot)||!['0','1',...(slot==='Top'?['2']:[])].includes(value))throw Error(arg)
  wear[slot]=Number(value)
 }
 const dir='sheets/'+Object.values(wear).join('')
 fs.mkdirSync(dir,{recursive:true})
 for(const [kind,poses] of Object.entries(clips))for(let d=0;d<8;d++){
  const sheet=new Uint32Array(640*640),normal=new Uint32Array(640*640).fill(0x8080ff)
  poses.forEach((pose,f)=>{
   const bump=new Uint32Array(H),frame=render(pose,d,bump,wear)
   blit(sheet,640,frame,(f%4)*N,(f>>2)*N)
   blit(normal,640,bump,(f%4)*N,(f>>2)*N)
  })
  png(dir+'/'+kind+'_d'+d+'.png',640,640,sheet)
  png(dir+'/'+kind+'_d'+d+'_normal.png',640,640,normal)
 }
}else{
 board('turn',[[blue],[sets.training],[sets.base]],[0,1,2,3,4,5,6,7],1,94)
 board('compare',[[blue],[sets.training],[sets.base]],[0,1,2,4],3,96)
 board('pants',[[{...sets.base,Pants:1}]],[0,1,2,4],3,96)
 board('boots',[[{...sets.base,Pants:1,Boots:1}]],[0,1,2,6],3,96)
 // 每个组合按实际三维深度独立投影。每行 8 个方向，每列分块存 24 套。
 const atlas=new Uint32Array(3072*3648)
 for(let n=0;n<96;n++){
  const wear={Hair:n&1,Top:Math.floor(n/32),Wrap:n>>1&1,Belt:n>>2&1,Pants:n>>3&1,Boots:n>>4&1}
  for(let d=0;d<8;d++){
   const px=render(clips.idle[0],d,null,wear)
   blit(atlas,3072,px,(Math.floor(n/24)*8+d)*96-32,n%24*152-4)
   if(n===1&&d===0)png('base.png',160,160,px)
  }
 }
 png('wardrobe.png',3072,3648,atlas)
 board('motion',[[blue,'walk',0],[sets.training,'walk',0],[sets.training,'run',3],[sets.training,'punch1',6]],[0,1,2,3],2,140)
}

