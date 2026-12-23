// Le seul module voix de la recette : ce que dit le lecteur d'écran, lu en texte.
// Côté hôte. VoiceOver et le navigateur tournent dans la VM (vm/voix-serveur.mjs) ; l'application
// reste sur l'hôte et la VM la joint par un tunnel SSH, sans que le serveur quitte la boucle locale.
import { spawn, spawnSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const VM = join(dirname(fileURLToPath(import.meta.url)), 'vm/vm.sh');
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
// Aides de VoiceOver (« Vous êtes actuellement sur bouton… »), dites quelques secondes après le focus : du bruit pour la recette.
const INDICE = /^Vous êtes actuellement (sur|dans) /;

// Minuscules, sans accents ni ponctuation : la comparaison porte sur les mots, pas sur la typographie.
export const normaliser = (s) => s.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z0-9]+/g, ' ').trim();
// Nombre de phrases du journal qui portent l'attendu : une chaîne (contenue, comparée normalisée),
// une RegExp (sur le texte brut), ou { texte, exact: true } quand la phrase doit être l'annonce seule.
export function compter(phrases, attendu) {
  const { texte, exact } = attendu instanceof RegExp || typeof attendu === 'string' ? { texte: attendu } : attendu;
  return phrases.filter((p) => texte instanceof RegExp ? texte.test(p.texte.replace(/\s+/g, ' '))
    : exact ? normaliser(p.texte) === normaliser(texte) : normaliser(p.texte).includes(normaliser(texte))).length;
}

// Juge l'écoute d'un critère. `prononce` : ce qui doit être dit ({ texte, exact, fois } pour compter une annonce) ;
// `nonPrononce` : ce qui ne doit pas l'être. Rend la liste des défauts, vide si l'écoute est conforme.
export function juger(phrases, { prononce, nonPrononce } = {}) {
  const defauts = [];
  const nom = (a) => String(a.texte ?? a);
  for (const a of [prononce].flat().filter(Boolean)) {
    const n = compter(phrases, a);
    if (n === 0) defauts.push(`non prononcé : « ${nom(a)} »`);
    else if (a.fois !== undefined && n !== a.fois) defauts.push(`« ${nom(a)} » prononcé ${n} fois, attendu ${a.fois}`);
  }
  for (const a of [nonPrononce].flat().filter(Boolean)) {
    if (compter(phrases, a) > 0) defauts.push(`prononcé à tort : « ${nom(a)} »`);
  }
  return defauts;
}

// Ouvre le lecteur d'écran de la VM. `ports` : ceux de l'application sur l'hôte (Rails, Vite), rendus
// visibles dans la VM sous le même localhost:port. Rend l'URL CDP du navigateur de la VM.
export async function ouvrirLecteur({ ports, cdp = Number(process.env.RECETTE_CDP_PORT ?? 9333) }) {
  const proc = spawn(VM, ['lecteur', String(cdp), ...ports.map(String)], { stdio: ['pipe', 'pipe', 'inherit'] });
  const attentes = new Map();
  let n = 0, mort = null;
  createInterface({ input: proc.stdout }).on('line', (ligne) => {
    let r; try { r = JSON.parse(ligne); } catch { return; } // bruit de connexion
    attentes.get(r.id)?.(r); attentes.delete(r.id);
  });
  proc.on('exit', (code) => { mort = `la session du lecteur d'écran s'est arrêtée (code ${code})`; attentes.forEach((f) => f({ ok: false, erreur: mort })); });
  const appeler = (cmd, args = {}, delai = 60000) => new Promise((resolve, reject) => {
    if (mort) return reject(new Error(mort));
    const id = ++n;
    const t = setTimeout(() => { attentes.delete(id); reject(new Error(`VM : « ${cmd} » sans réponse`)); }, delai);
    attentes.set(id, (r) => { clearTimeout(t); if (r.ok) resolve(r); else reject(new Error(`VM : ${r.erreur}`)); });
    proc.stdin.write(`${JSON.stringify({ id, cmd, ...args })}\n`);
  });

  let film = null; // base des fichiers du film en cours, dans la VM
  const { t: t0 } = await appeler('navigateur', { cdp }); // horloge de la VM : c'est elle qui date les phrases
  const lecteur = {
    cdp: `http://127.0.0.1:${cdp}`,
    demarrer: async () => { await appeler('demarrer', {}, 90000); await appeler('activer'); },
    activer: () => appeler('activer'),
    presser: (touche) => appeler('presser', { touche }),
    taper: (texte) => appeler('taper', { texte }),
    geste: (nom) => appeler('geste', { nom }),
    // Après une commande VoiceOver, les vraies touches n'arrivent plus à la page tant que le navigateur n'est pas réactivé.
    commande: async (nom) => { await appeler('commande', { nom }); await appeler('activer'); },
    // Amène le focus sur `cible` (un locator Playwright) comme le ferait l'usager : le script place le focus
    // sur l'élément tabulable précédent, puis une vraie touche Tab fait le dernier pas, que VoiceOver annonce.
    async atteindre(cible) {
      await cible.evaluate((el) => {
        const tabulables = [...document.querySelectorAll('a[href],button,input:not([type=hidden]),select,textarea,[tabindex]:not([tabindex="-1"])')]
          .filter((e) => !e.disabled && e.offsetParent !== null && !e.closest('#recette-host'));
        const i = tabulables.indexOf(el);
        if (i > 0) tabulables[i - 1].focus(); else { document.activeElement?.blur?.(); window.scrollTo(0, 0); }
      });
      await appeler('presser', { touche: 'Tab' });
    },
    repere: async () => (await appeler('repere')).repere,
    // Vidéo de l'écran de la VM. `filmer` rend l'instant du début, dans l'horloge des phrases ;
    // `finFilm` arrête la capture et dépose le fichier à `destination`, sur l'hôte.
    async filmer() {
      const base = `/tmp/film-${process.pid}`;
      const p = spawn(VM, ['filmer', base], { stdio: ['ignore', 'ignore', 'pipe'] });
      await new Promise((ok, ko) => {
        const delai = setTimeout(ok, 6000); // sans la ligne attendue, ffmpeg tourne quand même
        createInterface({ input: p.stderr }).on('line', (l) => { if (/Output #0/.test(l)) { clearTimeout(delai); ok(); } });
        p.on('exit', (code) => { clearTimeout(delai); ko(new Error(`ffmpeg s’est arrêté avant de filmer (code ${code})`)); });
      });
      film = base;
      return (await appeler('repere')).t - t0;
    },
    maintenant: async () => (await appeler('repere')).t - t0,
    async finFilm(destination) {
      if (!film) return null;
      const nom = `film-${process.pid}.mp4`;
      await appeler('finFilm', { base: film, nom }, 120000); film = null;
      spawnSync(VM, ['rapatrier', nom, destination], { stdio: 'inherit' });
      return destination;
    },
    // Ce qui a été dit depuis le repère. Une annonce polie arrive 2 à 4 s après l'action : on attend la
    // première phrase jusqu'à `max`, puis que VoiceOver se taise (`silence` ms sans rien de nouveau).
    async depuis(repere, { silence = 2500, max = 10000 } = {}) {
      const debut = Date.now();
      let phrases = [], calme = null;
      while (Date.now() - debut < max + (calme ? silence : 0)) {
        const r = await appeler('journal', { depuis: repere });
        if (r.phrases.length !== phrases.length) { phrases = r.phrases; calme = Date.now(); }
        if (calme && Date.now() - calme >= silence) break;
        await pause(300);
      }
      return phrases.filter(({ texte }) => !INDICE.test(texte)).map(({ t, texte }) => ({ t: t - t0, texte }));
    },
    async fermer() {
      await appeler('arreter', {}, 30000).catch(() => {});
      proc.stdin.end(); await pause(500); proc.kill();
    }
  };
  return lecteur;
}
