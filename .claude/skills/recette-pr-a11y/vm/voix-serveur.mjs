// Tourne DANS la VM : ouvre le Chromium que pilote l'hôte (CDP) et VoiceOver (Guidepup),
// et tient le journal horodaté de ce que VoiceOver dit. Reçoit une commande JSON par ligne
// sur l'entrée standard, répond une ligne JSON. Lancé par `vm.sh lecteur`, utilisé par voix.mjs.
import { chromium } from 'playwright';
import { voiceOver } from '@guidepup/guidepup';
import { createInterface } from 'node:readline';
import { execFile, spawn } from 'node:child_process';

const DUREE_MAX = Number(process.env.RECETTE_DUREE_MAX ?? 20 * 60) * 1000;
const journal = []; // { t: ms depuis l'époque, texte }
let navigateur = null, veille = null, actif = false;

// VoiceOver ne garde que sa dernière phrase, et Guidepup ne la relève qu'à ses propres commandes : une
// annonce de région live lui échappe. Un script JXA la lit en continu et signale chaque changement.
// Limite : deux phrases identiques à la suite ne se distinguent pas.
const VEILLE = `
const vo = Application('VoiceOver'); let dernier = null;
for (;;) {
  try { const p = vo.lastPhrase.content(); if (p !== dernier) { dernier = p; console.log(JSON.stringify({ t: Date.now(), texte: p })); } } catch (e) {}
  delay(0.08);
}`;
function veiller() {
  const proc = spawn('osascript', ['-l', 'JavaScript', '-e', VEILLE], { stdio: ['ignore', 'ignore', 'pipe'] });
  createInterface({ input: proc.stderr }).on('line', (ligne) => {
    try { const { t, texte } = JSON.parse(ligne); if (actif && texte?.trim()) journal.push({ t, texte: texte.trim() }); } catch { /* bruit */ }
  });
  return proc;
}
const relever = () => new Promise((r) => setTimeout(r, 250)); // laisse à la veille le temps de voir la phrase

const GESTES = ['next', 'previous', 'act', 'interact', 'stopInteracting'];
const commandes = {
  async navigateur({ cdp = 9333 }) {
    // L'écran de l'invité démarre en 1024×768 : trop petit pour la fenêtre de recette et pour la vidéo.
    await new Promise((ok) => execFile('displayplacer', ['id:1 res:1600x1000 hz:60 color_depth:7 scaling:off origin:(0,0) degree:0'], () => ok()));
    navigateur = await chromium.launch({ headless: false, args: ['--lang=fr-FR', `--remote-debugging-port=${cdp}`, '--window-size=1320,960', '--window-position=40,30'] });
    return { cdp, t: Date.now() };
  },
  async demarrer() {
    await voiceOver.start();
    actif = true; veille = veiller();
    return {};
  },
  // VoiceOver ne lit que l'application active, et les vraies touches vont à sa fenêtre principale.
  async activer() {
    await new Promise((ok, ko) => execFile('osascript', ['-e', 'tell application id "com.google.chrome.for.testing" to activate'], (e) => (e ? ko(e) : ok())));
    await relever(); return {};
  },
  async presser({ touche }) { await voiceOver.press(touche); await relever(); return {}; },
  async taper({ texte }) { await voiceOver.type(texte); await relever(); return {}; },
  async geste({ nom }) {
    if (!GESTES.includes(nom)) throw new Error(`geste inconnu : ${nom} (${GESTES.join(', ')})`);
    await voiceOver[nom](); await relever(); return {};
  },
  async commande({ nom }) { // une commande clavier de VoiceOver, par exemple findNextHeading
    const c = voiceOver.keyboardCommands[nom] ?? voiceOver.commanderCommands[nom];
    if (!c) throw new Error(`commande VoiceOver inconnue : ${nom}`);
    await voiceOver.perform(c); await relever(); return {};
  },
  async repere() { await relever(); return { repere: journal.length, t: Date.now() }; },
  async journal({ depuis = 0 }) { await relever(); return { phrases: journal.slice(depuis), repere: journal.length, t: Date.now() }; },
  async arreter() { await fermer(); return {}; }
};

let ferme = false;
async function fermer() {
  if (ferme) return; ferme = true;
  actif = false; veille?.kill();
  await voiceOver.stop().catch(() => {});
  await navigateur?.close().catch(() => {});
}
// Garde détaché : si ce processus meurt sans avoir pu fermer (connexion SSH coupée, runner tué),
// il arrête quand même VoiceOver et le navigateur. Aucune écoute ne survit à sa recette.
// `quit`, pas `killall` : tué, VoiceOver est relancé par le système tant que son réglage reste actif.
spawn('/bin/sh', ['-c', `while kill -0 ${process.pid} 2>/dev/null; do sleep 1; done; osascript -e 'tell application "VoiceOver" to quit' 2>/dev/null; pkill -f "Chrome for Testing" 2>/dev/null`],
  { detached: true, stdio: 'ignore' }).unref();
// Borne de fin : la connexion SSH qui tombe, ou la durée maximale, arrêtent VoiceOver et le navigateur.
const sortir = async () => { await fermer(); process.exit(0); };
setTimeout(sortir, DUREE_MAX).unref();
process.on('SIGTERM', sortir); process.on('SIGHUP', sortir); process.on('SIGINT', sortir);

const lignes = createInterface({ input: process.stdin });
lignes.on('close', sortir);
for await (const ligne of lignes) {
  let id = null;
  try {
    const { id: i, cmd, ...args } = JSON.parse(ligne); id = i;
    if (!commandes[cmd]) throw new Error(`commande inconnue : ${cmd}`);
    console.log(JSON.stringify({ id, ok: true, ...(await commandes[cmd](args)) }));
    if (cmd === 'arreter') process.exit(0);
  } catch (e) {
    console.log(JSON.stringify({ id, ok: false, erreur: `${e.message}${e.cause ? ` (${e.cause.message?.split('\n')[0]})` : ''}` }));
  }
}
