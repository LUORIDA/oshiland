import fs from 'node:fs';
import path from 'node:path';

const PROJECT_ROOT = path.resolve(import.meta.dirname, '..');
const MODELS_DIR = path.join(PROJECT_ROOT, 'assets', 'models');
fs.mkdirSync(MODELS_DIR, { recursive: true });

// Load .env
function loadEnv() {
  const envPath = path.join(PROJECT_ROOT, '.env');
  if (!fs.existsSync(envPath)) return;
  for (const raw of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq === -1) continue;
    const k = line.slice(0, eq).trim();
    const v = line.slice(eq + 1).trim().replace(/^["']|["']$/g, '');
    if (k && !process.env[k]) process.env[k] = v;
  }
}
loadEnv();

const API_KEY = (process.env.HUNYUAN3D_API_KEY || '').trim();
const MODEL_VER = (process.env.HUNYUAN3D_MODEL || '3.1').trim();
const BASE_URL = 'https://api.ai3d.cloud.tencent.com';

async function postJson(endpointPath, body) {
  if (!API_KEY || API_KEY.includes('在这里填入')) {
    throw new Error('请先打开 d:\\project\\XianxiaHD2D\\.env，填入你的 HUNYUAN3D_API_KEY (sk- 开头)');
  }
  let res;
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      res = await fetch(`${BASE_URL}${endpointPath}`, {
        method: 'POST',
        headers: {
          'Authorization': API_KEY,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(body),
      });
      break;
    } catch (e) {
      if (attempt === 3) {
        throw new Error(`Fetch failed (${endpointPath}): ${e.message} | cause: ${e.cause?.code || e.cause?.message || e.cause || 'unknown'}`);
      }
      await new Promise(r => setTimeout(r, 1500));
    }
  }
  const text = await res.text();
  let data;
  try { data = JSON.parse(text); } catch { throw new Error(`HTTP ${res.status}: ${text}`); }
  if (!res.ok || data?.Response?.Error || data?.Error || data?.error_code) {
    const err = data?.Response?.Error || data?.Error;
    const code = err?.Code || data?.error_code || res.status;
    const msg = err?.Message || data?.error_message || text;
    throw new Error(`API Error [${code}]: ${msg}`);
  }
  return data?.Response || data;
}

const PRESETS = {
  pavilion: {
    file: 'pavilion.glb',
    prompt: '中国传统古风修仙重檐八角飞檐仙亭，深青色琉璃瓦屋顶带优雅翘角，朱红色漆柱，雕花木栏杆与双层青石台阶，亭内悬挂金色宫灯，游戏PBR写实国风3D建筑模型，细节精致，结构完整对称',
  },
  stele: {
    file: 'sword_stele.glb',
    prompt: '古老沧桑的中式修仙青石剑碑，石碑表面雕刻发光青色道家符文，底座有风化裂纹与少许青苔，写实国风游戏PBR 3D道具模型',
  },
  lantern: {
    file: 'stone_lantern.glb',
    prompt: '中式古典道观青石古石灯，六角飞檐小石顶，镂空雕花灯笼窗，青苔古石质感，写实国风游戏PBR 3D道具模型',
  },
  furnace: {
    file: 'alchemy_furnace.glb',
    prompt: '中式修仙青铜八卦炼丹炉，三足两耳，炉身浮雕祥云与太极八卦纹饰，古铜鎏金质感，写实国风游戏PBR 3D道具模型',
  },
  giant_sword: {
    file: 'giant_sword.glb',
    prompt: '太古中式仙侠巨型玄铁古剑，宽厚沧桑的剑身布满古代道家云纹，青玉色剑脊，大气龙首护手，竖直摆放，写实国风游戏PBR 3D神兵模型',
  },
  cultivator: {
    file: 'cultivator.glb',
    prompt: '次世代国风仙侠3A游戏帅气青年男剑修全身3D角色，身材修长挺拔，面容俊朗冷峻，黑色长发束高马尾戴白玉发冠，身着月白与天青色多层云纹刺绣飘逸广袖仙袍，深青色交领滚金边，鎏金玉带悬青玉佩与朱红流苏，背后斜背一把华丽青玉仙剑，脚穿黑金云纹战靴，标准端正站姿，写实国风PBR游戏材质，布料褶皱与金属质感精细，无底座',
  },
  elder: {
    file: 'elder.glb',
    prompt: '中国仙侠白须老道长老全身3D角色，发髻插玉簪，长白胡须，藏青色金边宽袖道袍，手持拂尘，端庄站姿，写实国风游戏PBR 3D角色模型',
  },
};

async function generateOne(fileName, prompt, imagePath = null) {
  const outPath = path.join(MODELS_DIR, fileName.endsWith('.glb') ? fileName : `${fileName}.glb`);
  const req = {
    Model: MODEL_VER,
    EnablePBR: true,
    FaceCount: 40000,
  };
  if (imagePath) {
    const absImg = path.resolve(imagePath);
    const ext = path.extname(absImg).toLowerCase() === '.png' ? 'png' : 'jpeg';
    const b64 = fs.readFileSync(absImg).toString('base64');
    req.ImageUrl = { Url: `data:image/${ext};base64,${b64}` };
    console.log(`[Submit Image->3D] ${fileName} <- ${absImg}`);
  } else {
    req.Prompt = prompt;
    console.log(`[Submit Text->3D] ${fileName}: ${prompt.slice(0, 48)}...`);
  }

  const submitRes = await postJson('/v1/ai3d/submit', req);
  const jobId = submitRes.JobId || submitRes.job_id || submitRes.id;
  if (!jobId) throw new Error(`未返回 JobId: ${JSON.stringify(submitRes)}`);
  console.log(`  JobId: ${jobId}`);

  for (let i = 0; i < 150; i++) {
    await new Promise(r => setTimeout(r, 4000));
    const q = await postJson('/v1/ai3d/query', { JobId: jobId });
    const status = q.Status || q.status;
    process.stdout.write(`  [${i + 1}] Status: ${status}   \r`);
    if (status === 'DONE' || status === 'SUCCEEDED') {
      console.log(`\n  DONE! Downloading GLB...`);
      const files = q.ResultFile3Ds || q.result_file_3ds || [];
      const glbEntry = files.find(f => String(f.Type || f.type).toUpperCase() === 'GLB') || files[0];
      const url = glbEntry?.Url || glbEntry?.url;
      if (!url) throw new Error(`未找到下载链接: ${JSON.stringify(q)}`);
      const dl = await fetch(url);
      if (!dl.ok) throw new Error(`下载失败 HTTP ${dl.status}`);
      const buf = Buffer.from(await dl.arrayBuffer());
      fs.writeFileSync(outPath, buf);
      console.log(`  Saved -> ${outPath} (${(buf.length / 1024 / 1024).toFixed(2)} MB)`);
      return outPath;
    }
    if (status === 'FAIL' || status === 'FAILED') {
      throw new Error(`任务失败: ${q.ErrorCode || ''} ${q.ErrorMessage || JSON.stringify(q)}`);
    }
  }
  throw new Error(`任务超时: ${jobId}`);
}

async function main() {
  const args = process.argv.slice(2);
  if (args.length === 0 || args[0] === '--help') {
    console.log('用法:');
    console.log('  node tools/gen_hunyuan3d.mjs pavilion');
    console.log('  node tools/gen_hunyuan3d.mjs all');
    console.log('  node tools/gen_hunyuan3d.mjs custom 名称 "提示词"');
    console.log('  node tools/gen_hunyuan3d.mjs img 名称 图片路径');
    return;
  }

  if (args[0] === 'all') {
    const keys = ['pavilion', 'stele', 'lantern', 'furnace', 'giant_sword', 'cultivator'];
    await Promise.all(keys.map(k => generateOne(PRESETS[k].file, PRESETS[k].prompt)));
  } else if (args[0] === 'custom') {
    await generateOne(args[1], args.slice(2).join(' '));
  } else if (args[0] === 'img') {
    await generateOne(args[1], null, args[2]);
  } else {
    await Promise.all(args.map(k => {
      const p = PRESETS[k];
      if (!p) throw new Error(`未知预设: ${k}`);
      return generateOne(p.file, p.prompt);
    }));
  }
}

main().catch(err => {
  console.error('\nERROR:', err.message);
  process.exit(1);
});
