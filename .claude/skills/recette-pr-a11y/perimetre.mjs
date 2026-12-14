// Lit le diff d'une PR et propose le périmètre de la revue d'accessibilité : son régime et les critères RGAA touchés.
//   court-circuit : rien de rendu ni d'annoncé ne change, la revue s'arrête ;
//   marge         : un changement localisé, on joue les pages qui le rendent sur les critères touchés ;
//   totale        : une nouvelle fonctionnalité (pages, composants ou routes ajoutés), toute la grille applicable.
// La décision se prend sur ce qui est rendu, pas sur le type de fichier : un contrôleur qui change un flash,
// un modèle qui change un message de validation comptent. C'est une proposition : l'agent la confirme en lisant le diff.
// Usage : node perimetre.mjs <base> <tête> [--depot <dir>] [--pr <N>] [--out perimetre.json]
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { CRITERES } from './grille.mjs';

const { values: opts, positionals } = parseArgs({ allowPositionals: true, options: { depot: { type: 'string', default: '.' }, pr: { type: 'string' }, out: { type: 'string' } } });
const [base, tete] = positionals;
if (!base || !tete) { console.error('usage: perimetre.mjs <base> <tête> [--depot <dir>] [--pr <N>] [--out perimetre.json]'); process.exit(1); }
const git = (...args) => execFileSync('git', ['-C', opts.depot, ...args], { encoding: 'utf8', maxBuffer: 1 << 28 });
const sha = (ref) => git('rev-parse', ref).trim();

// Ce qui est rendu dans une page, par chemin.
/** @type {[RegExp, string][]} */
const RENDU = [
  [/^app\/views\/(?!.*mailer).*\.(erb|haml|builder)$/, 'vue'], [/^app\/components\/.*\.(erb|haml|rb|yml)$/, 'composant'],
  [/^app\/javascript\/.*\.(ts|tsx|js|jsx)$/, 'script'], [/^app\/(assets|javascript)\/.*\.(css|scss)$/, 'style'],
  [/^app\/assets\/images\//, 'image'], [/^app\/helpers\//, 'helper'], [/^config\/locales\/(?!.*mailer).*\.yml$/, 'texte'], [/^public\/.*\.html$/, 'page statique']
];
const HORS_PAGE = /^(spec|test|db|doc|lib\/tasks|\.github|\.claude|bin|config\/(?!locales|routes))|_spec\.rb$|\.md$|mailer/;
// Dans un fichier non rendu (contrôleur, modèle, concern), les lignes qui changent quand même ce qui est annoncé.
/** @type {[RegExp, string, string[]][]} */
const SIGNAUX = [
  [/\bflash(\.now)?\[|flash:|notice:|alert:/, 'message flash', ['7.5']],
  [/turbo_stream|\.turbo_stream\b/, 'retour turbo_stream', ['7.5', '7.4']],
  [/errors\.add|validates?(_\w+)?[ (]|message:/, 'message de validation', ['11.10', '11.11']],
  [/\brender\b|redirect_to|respond_to/, 'ce qui est rendu ou la page d’arrivée', ['7.4']],
  [/\btitle\b.*=|page_title/, 'titre de page', ['8.5', '8.6']]
];
// Dans un fichier rendu, ce que les lignes modifiées touchent, et les critères à ajouter au scénario.
/** @type {[string, RegExp, string[]][]} */
const THEMES = [
  ['annonces et régions live', /aria-live|role=["']?(status|alert|log)|turbo_stream|flash|fr-alert|toast|notice/, ['7.5']],
  ['erreurs de formulaire', /aria-invalid|aria-describedby|fr-error-text|fr-message--error|errors?\b|required|pattern=|maxlength/, ['11.10', '11.11']],
  ['titres', /<h[1-6]\b|%h[1-6]\b|\bfr-h[1-6]\b|role=["']?heading|aria-level/, ['9.1']],
  ['titre de page', /content_for\(?\s*:title|<title|page_title/, ['8.5', '8.6']],
  ['images', /<img\b|image_tag|<svg\b|%img|%svg|vite_asset|\.(png|jpe?g|svg|gif|webp)\b|\balt[=:]|aria-hidden/, ['1.1', '1.2', '1.3']],
  ['liens', /link_to|<a\b|%a\b|href[=:]/, ['6.1', '6.2']],
  ['nouvelle fenêtre', /target[=:]|_blank|new_tab/, ['13.2']],
  ['champs et étiquettes', /<input\b|<select\b|<textarea\b|form_with|form_for|f\.\w+_(field|area|select|box|button)|\blabel\b|placeholder|autocomplete/, ['11.1', '11.2', '11.13']],
  ['regroupements de champs', /fieldset|legend|radio|check_?box|role=["']?(group|radiogroup)/, ['11.5', '11.6', '11.7']],
  ['boutons', /<button\b|button_to|f\.submit|%button|\bfr-btn\b|role=["']?button/, ['11.9', '7.3']],
  ['tableaux', /<table\b|<th\b|<td\b|%table|%th\b|caption|scope[=:]/, ['5.4', '5.5', '5.6', '5.7']],
  ['listes', /<[uod]l\b|<li\b|%[uod]l\b|%li\b|<d[td]\b/, ['9.3']],
  ['composants pilotés par script', /aria-expanded|aria-haspopup|aria-controls|aria-selected|aria-pressed|aria-current|role=["']?(dialog|menu|menuitem|tab|tablist|tabpanel|combobox|listbox|option|switch|tooltip)|data-controller|data-action|fr-modal|dropdown|fr-collapse|fr-accordion/, ['7.1', '7.3', '7.4', '12.8', '12.9', '10.7']],
  ['focus', /focus|tabindex|autofocus|skiplink/, ['7.4', '10.7', '12.8', '12.7']],
  ['zones de la page', /<main\b|<nav\b|<header\b|<footer\b|<aside\b|role=["']?(banner|navigation|main|contentinfo|search|region)/, ['9.2', '12.6']],
  ['langue', /\blang[=:]/, ['8.7', '8.8']],
  ['documents à télécharger', /\.(pdf|docx?|odt|xlsx?|ods)\b|download/, ['13.3']],
  ['contenu masqué', /fr-sr-only|sr-only|visually-hidden|\bhidden\b|display:\s*none|aria-hidden/, ['10.8']]
];
/** @type {[string, string[]]} */
const STYLE = ['couleurs et présentation', ['3.1', '3.2', '3.3', '10.7', '10.11', '10.12']];
/** @type {[string, string[]]} */
const SCRIPT = ['composants pilotés par script', ['7.1', '7.3', '7.4', '12.8', '12.9', '10.7']];
/** @type {[string, string[]]} */
const TEXTE = ['textes modifiés (intitulés, messages)', ['6.1', '11.2', '11.9', '8.6']];

const statuts = git('diff', '--name-status', '--no-renames', `${base}...${tete}`).trim().split('\n').filter(Boolean).map((l) => { const [statut = '', chemin = ''] = l.split('\t'); return { statut, chemin }; });
const lignesModifiees = (chemin) => git('diff', '--unified=0', `${base}...${tete}`, '--', chemin).split('\n').filter((l) => /^[+-](?![+-])/.test(l)).map((l) => l.slice(1));

const criteres = {}; // id → raisons
const toucher = (ids, raison) => ids.forEach((id) => { (criteres[id] ||= new Set()).add(raison); });
const rendus = [], signaux = [], aConfirmer = [];
for (const f of statuts) {
  const nature = RENDU.find(([re]) => re.test(f.chemin))?.[1];
  const lignes = f.statut === 'D' ? [] : lignesModifiees(f.chemin);
  if (nature) {
    rendus.push({ ...f, nature });
    if (nature === 'style') toucher(STYLE[1], `${STYLE[0]} : ${f.chemin}`);
    if (nature === 'script') toucher(SCRIPT[1], `${SCRIPT[0]} : ${f.chemin}`);
    if (nature === 'texte') toucher(TEXTE[1], `${TEXTE[0]} : ${f.chemin}`);
    for (const [theme, re, ids] of THEMES) if (lignes.some((l) => re.test(l))) toucher(ids, `${theme} : ${f.chemin}`);
  } else if (!HORS_PAGE.test(f.chemin)) {
    for (const [re, quoi, ids] of SIGNAUX) {
      const l = lignes.find((x) => re.test(x) && !/^\s*#/.test(x));
      if (l) { signaux.push({ ...f, quoi, ligne: l.trim().slice(0, 140) }); toucher(ids, `${quoi} : ${f.chemin}`); }
    }
    // Un modèle ou un service peut changer une valeur affichée sans qu'aucun motif ne le montre : à lire.
    if (f.chemin.startsWith('app/') && !/^app\/(jobs|graphql|tasks)\//.test(f.chemin)) aConfirmer.push(f.chemin);
  }
}

// Régime. Totale : la PR ajoute des écrans (gabarits ou composants nouveaux) et de quoi y arriver (route ou contrôleur).
const gabaritsAjoutes = rendus.filter((f) => f.statut === 'A' && ['vue', 'composant'].includes(f.nature) && !f.chemin.endsWith('.yml'));
const routes = statuts.some((f) => f.chemin.startsWith('config/routes') && lignesModifiees(f.chemin).some((l) => /\b(get|post|patch|put|delete|resources?|namespace|scope|member|collection)\b/.test(l)));
const controleurAjoute = statuts.some((f) => f.statut === 'A' && f.chemin.startsWith('app/controllers/'));
const ecransAjoutes = gabaritsAjoutes.filter((f) => /\.(erb|haml)$/.test(f.chemin));
let regime, raisons;
if (!rendus.length && !signaux.length) {
  regime = 'court-circuit';
  raisons = [`Aucun des ${statuts.length} fichiers de la PR n’est un gabarit, un composant, un script, un style, une image ou un texte de l’interface.`,
    'Aucune ligne modifiée d’un contrôleur ou d’un modèle ne touche à un message flash, un retour turbo_stream, un message de validation ou ce qui est rendu.',
    ...(aConfirmer.length ? [`À confirmer en lisant le diff : ${aConfirmer.length} fichier(s) d’application modifié(s) pourraient changer une valeur affichée (${aConfirmer.slice(0, 5).join(', ')}${aConfirmer.length > 5 ? '…' : ''}).`] : [])];
} else if (ecransAjoutes.length && (routes || controleurAjoute)) {
  regime = 'totale';
  raisons = [`La PR ajoute ${ecransAjoutes.length} gabarit(s) (${ecransAjoutes.slice(0, 4).map((f) => f.chemin).join(', ')}${ecransAjoutes.length > 4 ? '…' : ''})${routes ? ' et des routes' : ''}${controleurAjoute ? ' et un contrôleur' : ''} : c’est une nouvelle fonctionnalité.`,
    'Toutes ses pages et son parcours complet se jouent, sur toute la grille applicable.'];
} else {
  regime = 'marge';
  raisons = [`La PR modifie ${rendus.length} fichier(s) rendu(s)${signaux.length ? ` et ${signaux.length} retour(s) ou message(s) hors gabarit` : ''}, sans ajouter de page : changement localisé.`,
    'On joue les pages qui le rendent, sur les critères touchés, avant et après.'];
}

const sortie = {
  pr: opts.pr ? Number(opts.pr) : null, base: sha(base), tete: sha(tete), regime, raisons,
  fichiers: { total: statuts.length, rendus, signaux, aConfirmer },
  criteres: Object.fromEntries(Object.keys(CRITERES).filter((id) => criteres[id]).map((id) => [id, [...criteres[id]]]))
};
if (opts.out) writeFileSync(resolve(opts.out), JSON.stringify(sortie, null, 2));

console.log(`Régime proposé : ${regime}`);
raisons.forEach((r) => console.log(`  ${r}`));
if (rendus.length) console.log(`\nFichiers rendus (${rendus.length}) :\n${rendus.slice(0, 30).map((f) => `  ${f.statut} ${f.nature.padEnd(10)} ${f.chemin}`).join('\n')}${rendus.length > 30 ? `\n  … ${rendus.length - 30} autres` : ''}`);
if (signaux.length) console.log(`\nRetours et messages hors gabarit :\n${signaux.map((f) => `  ${f.quoi} — ${f.chemin} : ${f.ligne}`).join('\n')}`);
if (regime !== 'court-circuit') {
  console.log(`\nCritères RGAA touchés (${Object.keys(sortie.criteres).length}), à reprendre dans \`a11y.criteres\` du scénario :`);
  for (const [id, r] of Object.entries(sortie.criteres)) console.log(`  ${id.padEnd(6)} ${CRITERES[id].mode.padEnd(8)} ${CRITERES[id].intitule}\n         ← ${r.slice(0, 2).map((x) => x.split(' : ')[0]).join(', ')}`);
  console.log(`\na11y: { regime: '${regime}', criteres: [${Object.keys(sortie.criteres).map((c) => `'${c}'`).join(', ')}] }`);
}
if (opts.out) console.log(`\npérimètre : ${resolve(opts.out)}`);
