// Écrit le compte rendu de la revue, seul document remis au relecteur et à l'experte : revue.md.
// Le verdict et ce qui demande une action sont en clair ; tout le reste (comment reproduire, ce qui est envoyé et dit,
// critères vérifiés, règles, défauts préexistants, non applicables, non couverts) est dans des accordéons.
// revue.json porte le statut de chacun des 106 critères du RGAA.
// Usage :
//   node compte-rendu.mjs <scenario.mjs> --apres <resultats> [--avant <resultats>] [--out <dossier>]
//   node compte-rendu.mjs --court-circuit <perimetre.json> [--out <dossier>]      (la PR ne change rien de ce qui est rendu)
// Écrit aussi, pour chaque défaut présent avant comme après, un projet d'issue dans issues/.
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { CRITERES, THEMES } from './grille.mjs';
import { cle } from './controles.mjs';
import { compter } from './voix.mjs';

const { values: opts, positionals } = parseArgs({
  allowPositionals: true,
  options: { avant: { type: 'string' }, apres: { type: 'string' }, out: { type: 'string' }, 'court-circuit': { type: 'string' } }
});
const die = (m) => { console.error(m); process.exit(1); };
const cell = (t) => String(t ?? '').replace(/\|/g, '\\|').replace(/\s*\n\s*/g, ' ').trim();
const ICONE = { conforme: '✅', 'non conforme': '❌', 'non applicable': '➖', 'à juger par un humain': '👁' };
const MODE = { dom: '🤖 DOM', clavier: '⌨️ clavier', voix: '🔊 voix', humain: '👁 humain' };
const FAMILLE = { images: 'aucune image', captcha: 'aucun CAPTCHA', cadres: 'aucun cadre', medias: 'aucun média', tableaux: 'aucun tableau', liens: 'aucun lien',
  listes: 'aucune liste', citations: 'aucune citation', groupes: 'aucun regroupement de champs', listesDeChoix: 'aucune liste de choix', boutons: 'aucun bouton',
  champs: 'aucun champ de formulaire', planDuSite: 'aucun lien vers un plan du site', recherche: 'aucun moteur de recherche', documents: 'aucun document en téléchargement',
  mouvement: 'aucun contenu en mouvement' };

const pliable = (titre, corps) => (corps.length ? ['<details>', `<summary>${titre}</summary>`, '', ...corps, '', '</details>', ''] : []);
function ecrire(out, lignesMd, json, resume) {
  mkdirSync(out, { recursive: true });
  writeFileSync(join(out, 'revue.md'), lignesMd.join('\n') + '\n');
  writeFileSync(join(out, 'revue.json'), JSON.stringify(json, null, 2));
  console.log(`compte rendu : ${join(out, 'revue.md')} — ${resume}`);
}
const decompte = (lignes) => Object.fromEntries(Object.keys(ICONE).map((s) => [s, lignes.filter((l) => l.statut === s).length]));

// ---- Court-circuit : rien de rendu ni d'annoncé ne change, aucun critère ne s'applique à la PR ----
if (opts['court-circuit']) {
  const p = JSON.parse(readFileSync(resolve(opts['court-circuit']), 'utf8'));
  if (p.regime !== 'court-circuit') die(`le périmètre dit « ${p.regime} », pas « court-circuit » : joue la revue`);
  const out = resolve(opts.out ?? dirname(resolve(opts['court-circuit'])));
  const lignes = Object.entries(CRITERES).map(([id, g]) => ({ id, intitule: g.intitule, mode: g.mode, statut: 'non applicable', preuve: 'La PR ne change rien de ce qui est rendu ou annoncé.', juge: 'script' }));
  ecrire(out, [
    `# Revue d’accessibilité : PR ${p.pr ? `#${p.pr}` : `${p.base.slice(0, 10)}…${p.tete.slice(0, 10)}`}`, '',
    '## Verdict', '',
    '**Rien à revoir pour l’accessibilité.** Aucun fichier de la PR ne change ce qu’une page rend ou ce qu’un lecteur d’écran annonce : la revue s’arrête là, sans rien jouer.', '',
    ...p.raisons.map((r) => `- ${r}`), '',
    'Ce n’est pas un constat de conformité des pages : c’est l’absence de changement à juger.', '',
    ...pliable(`Fichiers de la PR (${p.fichiers.total})`, [`Aucun n’est rendu, aucun ne change un message ou un retour.${p.fichiers.aConfirmer?.length ? ` Relus parce qu’ils pourraient changer une valeur affichée : ${p.fichiers.aConfirmer.map((f) => `\`${f}\``).join(', ')}.` : ''}`])
  ], { regime: 'court-circuit', perimetre: p, decompte: decompte(lignes), criteres: lignes }, 'court-circuit, rien à jouer');
  process.exit(0);
}

// ---- Revue jouée ----
const scenarioPath = resolve(positionals[0] ?? die('usage: compte-rendu.mjs <scenario.mjs> --apres <dir> [--avant <dir>] [--out <dir>]'));
const scenario = (await import(pathToFileURL(scenarioPath))).default;
const lire = (dir) => (dir && existsSync(join(dir, 'resultats.json')) ? JSON.parse(readFileSync(join(dir, 'resultats.json'), 'utf8')) : null);
const avant = lire(opts.avant), apres = lire(opts.apres) ?? die('--apres <dossier de résultats> est requis');
const out = resolve(opts.out ?? dirname(scenarioPath));
const regime = scenario.a11y?.regime ?? 'marge';
const perimetre = new Set([...(scenario.a11y?.criteres ?? []), ...scenario.etapes.flatMap((e) => [e.rgaa].flat().filter(Boolean))].map(String));

// Tous les constats d'un jeu, dédoublonnés : un même défaut relevé à chaque critère ne compte qu'une fois.
function constatsDe(run) {
  const vus = new Map();
  const noter = (c, page, etape) => {
    const k = cle(c);
    if (!vus.has(k)) vus.set(k, { ...c, cle: k, pages: new Set(), etapes: new Set() });
    vus.get(k).pages.add(page); if (etape) vus.get(k).etapes.add(etape);
  };
  for (const r of run?.resultats ?? []) for (const c of r.a11y?.constats ?? []) noter(c, r.a11y.page, r.etape);
  for (const p of run?.a11y?.pages ?? []) for (const c of p.constats) noter(c, p.page);
  return [...vus.values()].map((c) => ({ ...c, pages: [...c.pages], etapes: [...c.etapes] }));
}
const etats = (run) => [...(run?.resultats ?? []).map((r) => r.a11y).filter((a) => a?.inventaire), ...(run?.a11y?.pages ?? []).filter((p) => p.inventaire)];
const inventaireDe = (run) => etats(run).reduce((inv, e) => { for (const [k, v] of Object.entries(e.inventaire)) inv[k] = Math.max(inv[k] ?? 0, v); return inv; }, {});
const mmss = (s) => `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(Math.round(s % 60)).padStart(2, '0')}`;

const clesAvant = new Set(constatsDe(avant).map((c) => c.cle));
const constatsApres = constatsDe(apres).map((c) => ({ ...c, preexistant: avant ? clesAvant.has(c.cle) : null }));
const clesApres = new Set(constatsApres.map((c) => c.cle));
const corriges = constatsDe(avant).filter((c) => !clesApres.has(c.cle));

// Statut d'un critère dans un jeu. `constats` : ceux du jeu ; `comparer` : distingue ce qui existait déjà avant.
function statuer(id, run, constats, comparer, estAvant = false) {
  const g = CRITERES[id];
  const inventaire = inventaireDe(run);
  const clavierJoue = (run.a11y?.pages ?? []).some((p) => p.arrets > 0);
  const etapes = scenario.etapes.map((e, i) => ({ e, r: run.resultats.find((x) => x.etape === i + 1), i })).filter(({ e }) => [e.rgaa].flat().map(String).includes(id));
  const cs = constats.filter((c) => c.critere === id);
  const nc = cs.filter((c) => c.niveau === 'NC'), av = cs.filter((c) => c.niveau === 'AV');
  const nouveaux = comparer ? nc.filter((c) => !c.preexistant) : nc;
  const resume = (liste) => liste.slice(0, 3).map((c) => `${c.message}${c.selecteur ? ` (\`${c.selecteur}\`)` : ''}`).join(' ; ') + (liste.length > 3 ? ` ; et ${liste.length - 3} autre(s)` : '');

  // Nouvelle fonctionnalité : avant la PR elle n'existe pas, ses critères n'ont pas de statut à comparer.
  if (etapes.length && estAvant && regime === 'totale') return { statut: null };
  if (etapes.length) {
    const joues = etapes.filter(({ r }) => r);
    if (!joues.length) return { statut: 'à juger par un humain', preuve: 'Les critères du scénario sur ce point n’ont pas été joués.' };
    const ko = joues.filter(({ r }) => ['échec', 'non conforme'].includes(r.verdict));
    // Par critère du scénario : son verdict, l'annonce attendue telle qu'elle a été dite (sinon ce qui l'a été), et où la voir.
    const court = (t) => (t.length > 90 ? `${t.slice(0, 87)}…` : t);
    const preuve = joues.map(({ e, r, i }) => {
      const attendues = (r.entendu ?? []).filter((p) => [e.prononce].flat().filter(Boolean).some((a) => compter([p], a)));
      const dit = attendues.length ? `dit « ${court(attendues[0].texte)} »` : r.entendu?.length ? `dit ${r.entendu.slice(0, 2).map((p) => `« ${court(p.texte)} »`).join(' puis ')}` : r.entendu ? 'rien de dit' : null;
      const envoye = !r.entendu && r.a11y?.live?.length ? `envoyé « ${court(r.a11y.live.at(-1).texte)} » (${r.a11y.live.at(-1).type === 'inseree' ? 'région insérée remplie' : 'région mise à jour'})` : null;
      const ou = [`\`etape-${String(i + 1).padStart(2, '0')}.png\``, r.film !== undefined ? `vidéo ${mmss(r.film)}` : null].filter(Boolean).join(', ');
      const titre = e.titre.length > 60 ? `${e.titre.slice(0, 57)}…` : e.titre;
      return `n° ${i + 1} « ${titre} » ${[['échec', 'non conforme'].includes(r.verdict) ? `❌ ${r.verdict}` : `✓ ${r.verdict}`, (r.erreur ?? r.commentaire) && court(String(r.erreur ?? r.commentaire)), dit, envoye].filter(Boolean).join(' ; ')} (${ou})`;
    }).join(' · ') + (nouveaux.length ? ` · ${resume(nouveaux)}` : '');
    const humain = run.mode === 'guide' && run.juge !== 'agent';
    return { parScenario: true, statut: ko.length || nouveaux.length ? 'non conforme' : 'conforme', preuve, juge: humain ? 'un humain' : run.mode === 'guide' ? 'un agent' : 'script' };
  }
  if (g.famille && !(inventaire[g.famille] > 0)) return { statut: 'non applicable', preuve: `${FAMILLE[g.famille]} sur les pages jouées.`, juge: 'script' };
  if (nc.length) {
    return { statut: 'non conforme', preexistant: comparer && !nouveaux.length, preuve: `${resume(nouveaux.length ? nouveaux : nc)}. Page : ${(nouveaux[0] ?? nc[0]).pages[0]}.`, juge: 'script' };
  }
  const horsPerimetre = regime !== 'totale' && !perimetre.has(id);
  if (horsPerimetre && !g.suffit) return { statut: 'non applicable', preuve: `La PR n’y touche pas${av.length ? ` (à vérifier par ailleurs : ${resume(av)})` : ''}.`, juge: 'script' };
  if (av.length) return { statut: 'à juger par un humain', preexistant: comparer && av.every((c) => c.preexistant), preuve: `À vérifier : ${resume(av)}.` };
  const clavierSeul = g.auto && /^clavier/.test(g.auto);
  if (g.suffit && (!clavierSeul || clavierJoue)) {
    return { statut: 'conforme', preuve: `${g.auto} : aucun constat sur ${etats(run).length} état(s) de page${clavierSeul ? `, ${(run.a11y?.pages ?? []).reduce((n, p) => n + p.arrets, 0)} arrêts de tabulation` : ''}.`, juge: 'script' };
  }
  return { statut: 'à juger par un humain', preuve: g.mode === 'voix' ? `À écouter : le scénario n’a pas de critère qui l’écoute.${g.auto ? ' Le pré-contrôle automatique n’a rien relevé.' : ''}`
    : g.mode === 'clavier' ? 'À jouer au clavier : ni contrôle automatique ni critère du scénario.' : 'À regarder : aucun contrôle automatique ne peut en juger.' };
}

const lignes = Object.entries(CRITERES).map(([id, g]) => ({
  id, intitule: g.intitule, mode: g.mode, ...statuer(id, apres, constatsApres, !!avant),
  ...(avant ? { avant: statuer(id, avant, constatsDe(avant), false, true) } : {})
}));

// ---- Défauts présents avant comme après : listés à part, avec un projet d'issue ----
const preexistants = constatsApres.filter((c) => c.preexistant);
const groupes = new Map();
for (const c of preexistants) { const k = `${c.critere}|${c.regle}`; (groupes.get(k) ?? groupes.set(k, []).get(k)).push(c); }
const dirIssues = join(out, 'issues');
rmSync(dirIssues, { recursive: true, force: true });
const issues = [...groupes.entries()].map(([k, cs]) => {
  const [critere, regle] = k.split('|');
  const g = CRITERES[critere];
  const fichier = `rgaa-${critere}-${regle.replace(/[^a-z0-9-]+/gi, '-')}.md`;
  const titre = `Accessibilité (RGAA ${critere}) : ${cs[0].message.replace(/ : « .*$/, '').replace(/\.$/, '')}${cs.length > 1 ? `, ${cs.length} éléments` : ''}`;
  mkdirSync(dirIssues, { recursive: true });
  writeFileSync(join(dirIssues, fichier), [
    `# ${titre}`, '',
    `**Critère RGAA ${critere}**${g ? ` : ${g.intitule}` : ''}`, '',
    '## Constat', '',
    ...cs.map((c) => `- ${c.message}${c.selecteur ? `\n  - élément : \`${c.selecteur}\`` : ''}${c.extrait ? `\n  - extrait : \`${String(c.extrait).replace(/`/g, '\'')}\`` : ''}\n  - page : ${c.pages.join(', ')}`), '',
    '## Reproduire', '',
    `Ouvrir ${[...new Set(cs.flatMap((c) => c.pages))].join(', ')} avec le compte \`${scenario.persona ?? 'anonyme'}\`.`,
    g?.auto ? `Contrôle qui le relève : ${g.auto}.` : '', '',
    '## Contexte', '',
    `Relevé pendant la revue d’accessibilité de la PR #${scenario.pr ?? '—'}. Le défaut est présent avant comme après la PR : elle ne l’introduit pas et ne le corrige pas.`,
    cs.some((c) => c.niveau === 'AV') ? 'Niveau « à vérifier » : le contrôle automatique le signale, un humain confirme.' : 'Niveau « non conforme » : relevé par un contrôle automatique sans ambiguïté.', ''
  ].filter((l) => l !== null).join('\n'));
  return { critere, regle, titre, fichier: `issues/${fichier}`, elements: cs.length, niveau: cs.some((c) => c.niveau === 'NC') ? 'NC' : 'AV' };
});

const d = decompte(lignes);

// ---- Pour l'experte : la situation, ce qui est envoyé et dit à chaque critère, les règles en jeu ----
const dossier = scenario.dossier ?? {};
// regles.md : une section « ### identifiant » par règle.
const regles = Object.fromEntries(readFileSync(join(dirname(fileURLToPath(import.meta.url)), 'regles.md'), 'utf8')
  .split(/^### /m).slice(1).map((bloc) => { const [id, ...corps] = bloc.split('\n'); return [id.trim(), corps.join('\n').split(/^## /m)[0].trim()]; }));
const attendus = (i) => [scenario.etapes[i]?.prononce].flat().filter(Boolean);
const abrege = (t) => (t.length > 90 ? `${t.slice(0, 70).trim()} […] ${t.slice(-15).trim()}` : t);
const etapeDe = (run, i) => run?.resultats.find((r) => r.etape === i + 1);
// Les phrases longues sont abrégées ; l'annonce attendue est en gras. Le texte entier est dans resultats.json.
const dit = (r) => (!r ? 'non joué' : !r.entendu ? 'non écouté' : !r.entendu.length ? '(rien)' : r.entendu.map((p) =>
  (attendus(r.etape - 1).some((a) => compter([p], a)) ? `**« ${p.texte} »**` : `« ${abrege(p.texte)} »`)).join(' puis '));
const envoye = (r) => (r?.envoye?.length ? r.envoye : (r?.a11y?.live ?? []).map((l) => `${l.nature} : ${l.texte}`)).join(' ; ') || '(rien)';
// Une annonce attendue suivie de près par une autre phrase a pu être coupée : le relevé texte ne le dit pas, la bande son si.
const coupees = (apres.resultats ?? []).flatMap((r) => (r.entendu ?? []).slice(0, -1).map((p, k) => ({ r, p, suivante: r.entendu[k + 1] }))
  .filter(({ r, p, suivante }) => suivante.t - p.t < 1500 && attendus(r.etape - 1).some((a) => compter([p], a))));
const reglesCitees = [...new Set(scenario.etapes.map((e) => e.regle).filter(Boolean))];
const introduits = lignes.filter((l) => l.statut === 'non conforme' && !l.preexistant);
const verifies = lignes.filter((l) => ['conforme', 'non conforme'].includes(l.statut) && !l.preexistant);
const corrigesParLaPr = lignes.filter((l) => l.avant?.statut === 'non conforme' && l.statut === 'conforme');
// Ce que le relecteur doit trancher : seulement ce que la PR touche. Le reste de la grille humaine n'est pas son sujet.
const aTrancher = lignes.filter((l) => l.statut === 'à juger par un humain' && !l.preexistant && perimetre.has(l.id));
const nonCouverts = lignes.filter((l) => l.statut === 'à juger par un humain' && !l.preexistant && !perimetre.has(l.id));
const nonApplicables = lignes.filter((l) => l.statut === 'non applicable');
const pages = [...new Set(etats(apres).map((e) => e.page))];
const prouves = verifies.filter((l) => l.parScenario), automatiques = verifies.filter((l) => !l.parScenario);
const ids = (liste) => liste.map((l) => l.id).join(', ');
const parTheme = (liste) => Object.entries(THEMES).map(([n, nom]) => [nom, liste.filter((l) => l.id.split('.')[0] === n)]).filter(([, ls]) => ls.length).map(([nom, ls]) => `- ${nom} : ${ids(ls)}`);
const parRaison = (liste) => Object.entries(liste.reduce((g, l) => { (g[l.preuve.split(' (à vérifier')[0]] ||= []).push(l); return g; }, {})).map(([raison, ls]) => `- ${raison.replace(/\.$/, '')} : ${ids(ls)}`);
const nomVideo = (run) => run?.film && `${basename(dirname(run.film.fichier))}/${basename(run.film.fichier)}`;

const md = [
  `# Revue d’accessibilité : ${scenario.titre}`, '',
  `PR #${scenario.pr ?? '—'} · régime ${regime} · persona \`${scenario.persona ?? 'anonyme'}\`${apres.lecteur ? ` · écouté avec ${apres.lecteur}` : ' · sans lecteur d’écran'}`, '',
  ...(dossier.enBref ?? scenario.contexte ? [dossier.enBref ?? scenario.contexte, ''] : []),
  '## Verdict', '',
  introduits.length ? `**${introduits.length} non-conformité(s) à corriger avant de fusionner** : ${ids(introduits)}.` : `**Aucune non-conformité imputable à la PR** sur les ${verifies.length} critères RGAA vérifiés.`, '',
  ...(corrigesParLaPr.length ? [`- La PR corrige : ${corrigesParLaPr.map((l) => `${l.id} « ${l.intitule} »`).join(', ')} Non conforme avant, conforme après.`] : []),
  ...(aTrancher.length || dossier.aTrancher ? [`- ${aTrancher.length + (dossier.aTrancher ? 1 : 0)} point(s) à trancher, ci-dessous.`] : []),
  ...(issues.length ? [`- ${issues.length} défaut(s) déjà présent(s) avant la PR, hors verdict : un projet d’issue est rédigé pour chacun.`] : []),
  ...(apres.film ? [`- Vidéo avec la voix de VoiceOver : \`${nomVideo(apres)}\`${avant?.film ? ` (après), \`${nomVideo(avant)}\` (avant)` : ''}.`] : []),
  '',
  ...(introduits.length ? ['## À corriger', '', '| Critère | Ce qui ne va pas | Où le voir |', '|---|---|---|',
    ...introduits.map((l) => `| ${l.id} ${cell(l.intitule)} | ${cell(l.preuve)} | ${l.juge ?? ''} |`), ''] : []),
  ...(aTrancher.length || dossier.aTrancher ? ['## À trancher', '',
    ...(dossier.aTrancher ? [`- **Question à l’experte.** ${dossier.aTrancher}`] : []),
    ...aTrancher.map((l) => `- **${l.id}** ${l.intitule} ${l.preuve}`), ''] : []),
  ...pliable('Reproduire', [...(scenario.donnees ? [scenario.donnees.split('\n')[0], ''] : []), ...scenario.etapes.map((e, i) => `${i + 1}. ${e.consigne}`)]),
  ...pliable('Ce que la page envoie, ce que le lecteur d’écran dit', [
    `| # | Critère du scénario | Envoyé par la page | ${avant ? 'Dit avant | ' : ''}Dit après |`, `|---|---|---|${avant ? '---|' : ''}---|`,
    ...scenario.etapes.map((e, i) => `| ${i + 1} | ${cell(e.titre)} | ${cell(envoye(etapeDe(apres, i)))} | ${avant ? `${cell(dit(etapeDe(avant, i)))} | ` : ''}${cell(dit(etapeDe(apres, i)))} |`),
    ...(coupees.length ? ['', 'À écouter dans la vidéo, l’annonce ayant pu être coupée par la phrase suivante :', '',
      ...coupees.map(({ r, p, suivante }) => `- critère ${r.etape}${r.film !== undefined ? `, vers ${mmss(r.film)}` : ''} : « ${abrege(p.texte)} », suivie ${suivante.t - p.t} ms plus tard de « ${abrege(suivante.texte)} ».`)] : [])]),
  ...pliable(`Critères vérifiés (${verifies.length})`, [
    ...(prouves.length ? ['**Prouvés par le scénario**', '',
      `| Critère | ${avant ? 'Avant | ' : ''}Après | Preuve |`, `|---|${avant ? '---|' : ''}---|---|`,
      ...prouves.map((l) => `| ${l.id} ${cell(l.intitule)} | ${avant ? `${l.avant?.statut ? `${ICONE[l.avant.statut]} ${l.avant.statut}` : 'absent'} | ` : ''}${ICONE[l.statut]} ${l.statut} | ${cell(l.preuve)} |`), ''] : []),
    ...(automatiques.length ? [`**Contrôles automatiques sans constat**, sur ${etats(apres).length} état(s) de page et ${(apres.a11y?.pages ?? []).reduce((n, p) => n + p.arrets, 0)} arrêts de tabulation : ${ids(automatiques)}.`] : [])]),
  ...pliable(`Les règles en jeu (${reglesCitees.length})`, reglesCitees.flatMap((id) => [`**${id}**`, '', regles[id] ?? '_Règle absente de regles.md : à écrire._', ''])),
  ...pliable('Le correctif', dossier.correctif ? [dossier.correctif] : []),
  ...pliable(`Défauts déjà là avant la PR (${issues.length})`, issues.length ? [
    'Ils ne changent pas le verdict. Aucune issue n’est créée : les projets sont dans `issues/`.', '',
    '| Critère | Défaut | Éléments | Projet d’issue |', '|---|---|---|---|', ...issues.map((i) => `| ${i.critere} | ${cell(i.titre)} | ${i.elements} | \`${i.fichier}\` |`)] : []),
  ...pliable(`Non applicables (${nonApplicables.length})`, parRaison(nonApplicables)),
  ...pliable(`Non couverts par cette revue (${nonCouverts.length})`, nonCouverts.length ? [
    'Critères qui demandent un jugement humain ou une écoute, et que la PR ne touche pas directement. Ils relèvent d’un audit, pas de cette revue.', '', ...parTheme(nonCouverts)] : []),
  ...pliable('Ce qui a été joué', [
    `- ${scenario.etapes.length} critère(s) du scénario, ${avant ? 'sur la version d’avant puis celle d’après' : 'sur une seule version'}.`,
    `- ${etats(apres).length} état(s) de page contrôlés (axe-core et contrôles du dépôt) sur ${pages.join(', ')}.`,
    `- Parcours au clavier : ${(apres.a11y?.pages ?? []).map((p) => `${p.page}, ${p.arrets} arrêts${p.complet ? '' : ' (interrompu)'}${p.film !== undefined ? `, vidéo à ${mmss(p.film)}` : ''}`).join(' ; ') || 'non joué'}.`,
    `- Jugé par ${apres.mode === 'guide' && apres.juge !== 'agent' ? 'un humain' : 'le script'}.`]),
  ...pliable('Limites', [
    `- ${apres.lecteur ? 'VoiceOver avec Chromium n’est pas dans l’environnement de test du RGAA : un « conforme » à la voix prouve un comportement, pas une conformité.' : 'Aucun lecteur d’écran dans cette revue : rien de ce qui s’écoute n’est vérifié.'}`,
    '- Un « conforme » vaut pour les pages et les états joués, pas pour l’application.',
    '- Le relevé texte note une phrase dès que VoiceOver la commence : pour une annonce qui porte le verdict, c’est la bande son de la vidéo qui fait foi.'])
];
ecrire(out, md, { pr: scenario.pr, regime, decompte: d, introduits: introduits.map((l) => l.id), aTrancher: aTrancher.map((l) => l.id), criteres: lignes, preexistants: issues, corriges: corriges.map(({ critere, regle, message }) => ({ critere, regle, message })) },
  `${verifies.length} vérifiés, ${introduits.length} à corriger, ${aTrancher.length + (dossier.aTrancher ? 1 : 0)} à trancher, ${issues.length} préexistant(s)`);
