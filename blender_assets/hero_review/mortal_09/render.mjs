// 从 Blender 实际求值的姿势矩阵进行正交投影和逐三角形深度遮挡。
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
function render(pose,d,bump){
 const depth=new Float32Array(H).fill(-1e5),pixels=new Uint32Array(H),face=new Uint8Array(H)
 const a=Math.PI*d/4,c=Math.cos(a),s=Math.sin(a), pitch=Math.tan(23.5*Math.PI/180)
 for(const [part,[verts,faces]] of Object.entries(model)){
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
    const L=light+(.027*f)+(m==='skin'?.20:0)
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
 if(d===2||d===6)eye(bx-sign*2,by+2,-sign)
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
function study(frames){
 const panel=new Uint32Array(900*576).fill(0xefe1cb)
 frames.forEach((frame,i)=>blit(panel,900,frame,300*i-90,48,3))
 png('study.png',900,576,panel)
}
study([0,1,2].map(d=>render(clips.idle[0],d)))
if(process.argv.includes('--study'))process.exit(0)
const folder='mortal'
for(const name of [folder,'sheets'])fs.mkdirSync(name,{recursive:true})
const all={}
for(let [kind,poses] of Object.entries(clips)){
 all[kind]=[]
 for(let d=0;d<8;d++){
  const sheet=new Uint32Array(640*640),normalSheet=new Uint32Array(640*640).fill(0x8080ff)
  all[kind][d]=poses.map((pose,f)=>{
   const bump=new Uint32Array(H),frame=render(pose,d,bump)
   blit(normalSheet,640,bump,(f%4)*N,(f>>2)*N)
   png(folder+'/'+kind+'_d'+d+'_f'+f+'.png',N,N,frame)
   if(kind==='idle'&&!f)png(folder+'/idle_d'+d+'.png',N,N,frame)
   blit(sheet,640,frame,(f%4)*N,(f>>2)*N)
   return frame
  })
  png('sheets/'+kind+'_d'+d+'.png',640,640,sheet)
  png('sheets/'+kind+'_d'+d+'_normal.png',640,640,normalSheet)
 }
}
fs.writeFileSync(folder+'/palette.json',JSON.stringify({w:N,h:N,charH:131,footY:144,worldHeight:1.48}))
const strip=new Uint32Array(1440*288).fill(0xefe1cb)
for(let d=0;d<8;d++)blit(strip,1440,all.idle[d][0],180*d+10,64)
png('turn.png',1440,288,strip)
const baseKeys=['idle','walk','run','jump']
const punchKeys=['punch1','punch2','punch3'].filter(k=>all[k])
const panel=new Uint32Array(1440*1152).fill(0xe3dbc8)
baseKeys.forEach((key,j)=>[0,2,4,6,8,12].forEach((i,x)=>blit(panel,1440,all[key][1][i],240*x+40,288*j+64)))
png('poses.png',1440,1152,panel)
if(punchKeys.length){
 const ppanel=new Uint32Array(1440*288*punchKeys.length).fill(0xe3dbc8)
 punchKeys.forEach((key,j)=>[0,2,4,5,6,10].forEach((i,x)=>blit(ppanel,1440,all[key][1][i],240*x+40,288*j+64)))
 png('punch_poses.png',1440,288*punchKeys.length,ppanel)
}
// 独立 SpriteFrames 资源。移动与拳脚共用脚底定位，角色位移由控制器负责。
const pack='../../../assets/animations/mortal_09'
fs.mkdirSync(pack,{recursive:true})
const fps={idle:8,walk:20,run:25,jump:24/1.125,punch1:32,punch2:30,punch3:26}
let refs='',regions='',anims=[]
for(const key of Object.keys(all))for(let d=0;d<8;d++){
 const id=key+'_d'+d
 fs.copyFileSync('sheets/'+id+'_normal.png',pack+'/'+id+'_normal.png')
 fs.copyFileSync('sheets/'+id+'.png',pack+'/'+id+'.png')
 refs+='[ext_resource type="Texture2D" path="res://assets/animations/mortal_09/'+id+'.png" id="'+id+'"]\n'
 const entries=[]
 for(let i=0;i<16;i++){
  const sub='Atlas_'+id+'_'+i
  regions+='\n[sub_resource type="AtlasTexture" id="'+sub+'"]\natlas = ExtResource("'+id+'")\nregion = Rect2('+(N*(i%4))+', '+(N*(i>>2))+', 160, 160)\n'
  entries.push('{"duration": 1.0, "texture": SubResource("'+sub+'")}')
 }
 anims.push('{"frames": ['+entries.join(', ')+'], "loop": '+(key!=='jump'&&!key.startsWith('punch'))+', "name": &"'+id+'", "speed": '+(fps[key]||24).toFixed(5)+'}')
}
fs.writeFileSync(pack+'/mortal_09.tres','[gd_resource type="SpriteFrames" format=3]\n\n'+refs+regions+'\n[resource]\nanimations = ['+anims.join(',\n')+']\n')

// 动作预览把重心位移单独叠到跳跃上，不写进游戏帧。
import {spawnSync} from 'node:child_process'
const jumpY=[0,0,0,0,3,12,19,23,25,24,20,13,5,0,0,0]
let gif=Buffer.alloc(1440*432*3*96)
for(let t=0;t<96;t++){
 const px=new Uint32Array(1440*432).fill(0xece5d4)
 px.fill(0xddd3bc,1440*342)
 for(let j=0;j<4;j++){
  const key=baseKeys[j], dir=[0,1,2,1][j]
  const f=key==='jump'?Math.min(15,t%24):Math.floor(t*[1/3,5/6,25/24,8/9][j])%16
  const h=key==='jump'?jumpY[f]:0
  const x=60+j*120
  for(let a=-72;a<=72;a++)for(let b=-4;b<=4;b++){
   if((a/(57-h*.51))**2+(b/3.4)**2<1)px[(b+363)*1440+a+3*x]=0xb9ad97
  }
  blit(px,1440,all[key][dir][f],3*x-160,74-3*h,2)
 }
 for(let j=0;j<px.length;j++)gif.writeUIntBE(px[j],(t*px.length+j)*3,3)
}
let result=spawnSync('ffmpeg',['-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','1440x432','-r','24','-i','pipe:0','-filter_complex','split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=none','-loop','0','actions.gif'],{input:gif})
if(result.status)throw Error(result.stderr.toString())
const pics=baseKeys.flatMap(k=>all[k].map((_,i)=>'data:image/png;base64,'+fs.readFileSync('sheets/'+k+'_d'+i+'.png').toString('base64')))
fs.writeFileSync('preview.html',fs.readFileSync('template.txt','utf8').replace('SPRITES',JSON.stringify(pics)).replace('LIFT',JSON.stringify(jumpY)))


