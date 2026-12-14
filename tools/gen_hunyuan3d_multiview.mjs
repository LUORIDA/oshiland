import fs from 'node:fs';
import path from 'node:path';

const PROJECT_ROOT = path.resolve(import.meta.dirname, '..');
const MODELS_DIR = path.join(PROJECT_ROOT, 'assets', 'models');
fs.mkdirSync(MODELS_DIR, { recursive: true });

// Load .env
const envPath = path.join(PROJECT_ROOT, '.env');
if (fs.existsSync(envPath)) {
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

const API_KEY = (process.env.HUNYUAN3D_API_KEY || '').trim();
const MODEL_VER = (process.env.HUNYUAN3D_MODEL || '3.1').trim();
const BASE_URL = 'https://api.ai3d.cloud.tencent.com';

async function postJson(endpointPath, body) {
  const res = await fetch(`${BASE_URL}${endpointPath}`, {
    method: 'POST',
    headers: {
      'Authorization': API_KEY,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });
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

function toB64(p) {
  return fs.readFileSync(path.resolve(p)).toString('base64');
}

function toDataUrl(p) {
  const ext = path.extname(p).toLowerCase() === '.png' ? 'png' : 'jpeg';
  return `data:image/${ext};base64,${toB64(p)}`;
}

async function run() {
  const outName = process.argv[2] || 'dragon_stele_raw.glb';
  const viewsDir = process.argv[3] || 'd:/project/XianxiaHD2D/assets/refs/stele_views';
  const faceCount = Number(process.argv[4] || 100000);
  const outPath = path.join(MODELS_DIR, outName);

  const frontP = path.join(viewsDir, 'front.png');
  const rightP = path.join(viewsDir, 'right.png');
  const leftP  = path.join(viewsDir, 'left.png');
  const backP  = path.join(viewsDir, 'back.png');

  // Try official Tencent Hunyuan 3D Pro MultiView schema (ImageBase64=front + MultiViewImages=[left,right,back])
  // Note: schema validation errors cost 0 credits; we fall back cleanly to single front view if rejected!
  const attempts = [
    {
      label: 'MultiView (ImageBase64 + MultiViewImages[ViewImageBase64])',
      body: {
        Model: MODEL_VER,
        EnablePBR: true,
        FaceCount: faceCount,
        ImageBase64: toB64(frontP),
        MultiViewImages: [
          { ViewType: 'left',  ViewImageBase64: toB64(leftP) },
          { ViewType: 'right', ViewImageBase64: toB64(rightP) },
          { ViewType: 'back',  ViewImageBase64: toB64(backP) },
        ],
      },
    },
    {
      label: 'MultiView (ImageUrl + MultiViewImages[ViewImageUrl])',
      body: {
        Model: MODEL_VER,
        EnablePBR: true,
        FaceCount: faceCount,
        ImageUrl: { Url: toDataUrl(frontP) },
        MultiViewImages: [
          { ViewType: 'left',  ViewImageUrl: toDataUrl(leftP) },
          { ViewType: 'right', ViewImageUrl: toDataUrl(rightP) },
          { ViewType: 'back',  ViewImageUrl: toDataUrl(backP) },
        ],
      },
    },
    {
      label: 'Single Front View High-Res PBR (ImageUrl)',
      body: {
        Model: MODEL_VER,
        EnablePBR: true,
        FaceCount: faceCount,
        ImageUrl: { Url: toDataUrl(frontP) },
      },
    },
  ];

  let submitRes = null;
  for (const a of attempts) {
    try {
      console.log(`[Trying] ${a.label}...`);
      submitRes = await postJson('/v1/ai3d/submit', a.body);
      console.log(`[Accepted] ${a.label}!`);
      break;
    } catch (e) {
      console.log(`[Rejected] ${a.label}: ${e.message}`);
    }
  }
  if (!submitRes) throw new Error('All submission schemas failed!');

  const jobId = submitRes.JobId || submitRes.job_id || submitRes.id;
  if (!jobId) throw new Error(`No JobId returned: ${JSON.stringify(submitRes)}`);
  console.log(`JobId: ${jobId}`);

  for (let i = 0; i < 180; i++) {
    await new Promise(r => setTimeout(r, 4000));
    const q = await postJson('/v1/ai3d/query', { JobId: jobId });
    const status = q.Status || q.status;
    console.log(`[${i + 1}] Status: ${status}`);
    if (status === 'DONE' || status === 'SUCCEEDED') {
      const files = q.ResultFile3Ds || q.result_file_3ds || [];
      const glbEntry = files.find(f => String(f.Type || f.type).toUpperCase() === 'GLB') || files[0];
      const url = glbEntry?.Url || glbEntry?.url;
      if (!url) throw new Error(`No GLB URL in response: ${JSON.stringify(q)}`);
      console.log(`Downloading GLB from ${url}...`);
      const dl = await fetch(url);
      if (!dl.ok) throw new Error(`Download failed HTTP ${dl.status}`);
      const buf = Buffer.from(await dl.arrayBuffer());
      fs.writeFileSync(outPath, buf);
      console.log(`SAVED_HUNYUAN_GLB: ${outPath} (${(buf.length / 1024 / 1024).toFixed(2)} MB)`);
      return;
    }
    if (status === 'FAIL' || status === 'FAILED') {
      throw new Error(`Job failed: ${q.ErrorCode || ''} ${q.ErrorMessage || JSON.stringify(q)}`);
    }
  }
  throw new Error(`Timeout waiting for job ${jobId}`);
}

run().catch(err => {
  console.error('ERROR:', err.message);
  process.exit(1);
});
