// Export des clips dans le navigateur avec ffmpeg.wasm.
//
// Le chargeur (dossier ffmpeg/, licence MIT) est servi par l'app elle-même ;
// le moteur FFmpeg (~30 Mo) vient du CDN gratuit jsDelivr, une seule fois,
// puis reste en cache dans le navigateur. Tout le calcul se fait sur
// l'appareil : la vidéo n'est envoyée nulle part.
import { FFmpeg } from './ffmpeg/index.js';
import { CORE_URL, CORE_MT_URL } from './ffmpeg/const.js';

// Le navigateur refuse de lancer des threads depuis un autre site : on
// télécharge le moteur puis on le sert depuis la page (URL « blob: »).
async function toBlobURL(url, type) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`Téléchargement impossible : ${url}`);
  return URL.createObjectURL(new Blob([await response.arrayBuffer()], { type }));
}

let ffmpeg = null;
let loading = null;
let lastTime = 0;
let progressHandler = null;

async function load() {
  if (ffmpeg) return ffmpeg;
  if (!loading) {
    loading = (async () => {
      const instance = new FFmpeg();
      instance.on('log', ({ message }) => {
        // « time=00:00:12.34 » : avancement de l'encodage.
        const m = /time=(\d+):(\d+):(\d+(?:\.\d+)?)/.exec(message);
        if (m && progressHandler) {
          lastTime = (+m[1]) * 3600 + (+m[2]) * 60 + parseFloat(m[3]);
          progressHandler(lastTime);
        }
      });
      // Version multi-cœurs si la page le permet (en-têtes COOP/COEP de
      // server.js), sinon version simple.
      const base = (self.crossOriginIsolated ? CORE_MT_URL : CORE_URL)
        .replace('/umd/', '/esm/');
      await instance.load({
        coreURL: await toBlobURL(base, 'text/javascript'),
        wasmURL: await toBlobURL(base.replace(/\.js$/, '.wasm'), 'application/wasm'),
      });
      ffmpeg = instance;
      return instance;
    })();
    loading.catch(() => { loading = null; });
  }
  return loading;
}

/**
 * opts : { input: Uint8Array, args: string[], ass: string|null,
 *          font: Uint8Array, onProgress: (secondes) => void }
 * Les chemins utilisés dans args : /in, /subs.ass, /fonts, /out.mp4.
 */
async function exportClip(opts) {
  const f = await load();
  progressHandler = opts.onProgress || null;
  try {
    await f.writeFile('/in', opts.input);
    await f.createDir('/fonts').catch(() => {});
    await f.writeFile('/fonts/Montserrat-ExtraBold.ttf', opts.font);
    if (opts.ass) await f.writeFile('/subs.ass', opts.ass);

    const code = await f.exec(Array.from(opts.args));
    if (code !== 0) throw new Error(`FFmpeg a échoué (code ${code})`);
    const data = await f.readFile('/out.mp4');
    return data;
  } finally {
    progressHandler = null;
    for (const p of ['/in', '/out.mp4', '/subs.ass']) {
      await f.deleteFile(p).catch(() => {});
    }
  }
}

/** Arrête l'export en cours. */
function cancelExport() {
  if (ffmpeg) {
    ffmpeg.terminate();
    ffmpeg = null;
    loading = null;
  }
}

/** Télécharge le fichier (ordinateur) ; retourne true si fait. */
function downloadFile(bytes, name) {
  const url = URL.createObjectURL(new Blob([bytes], { type: 'video/mp4' }));
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 60000);
  return true;
}

/** Feuille de partage du téléphone (TikTok, galerie…) si disponible. */
async function shareFile(bytes, name) {
  const file = new File([bytes], name, { type: 'video/mp4' });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: name });
      return true;
    } catch (_) {
      return false; // annulé par l'utilisateur
    }
  }
  return false;
}

window.aiClipThis = { exportClip, cancelExport, downloadFile, shareFile };
