// Contrôles d'accessibilité génériques de la revue : ils ne connaissent ni la page ni la PR.
// Le runner de /recette-pr les joue à chaque critère (DOM de la page, annonces et focus pendant l'action)
// et en fin de recette (parcours au clavier de chaque page vue). Un scénario n'en réécrit aucun.
// Repris et adaptés de l'audit du dépôt. Un constat : { critere, regle, niveau, message, selecteur, extrait }.
//   niveau NC : non conforme, certain ; AV : à vérifier par un humain.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { AXE_RGAA } from './grille.mjs';

const pause = (ms) => new Promise((r) => setTimeout(r, ms));
let axeSource = null;
const axe = () => (axeSource ??= readFileSync(createRequire(import.meta.url).resolve('axe-core/axe.min.js'), 'utf8'));
// Les outils de recette (panneau, bandeau d'un scénario) ne font pas partie de la page jugée.
const HORS_PAGE = ['.profiler-results', '#recette-host', '[data-recette-outil]', '.recette-miroir', '#recette-curseur'];

// Deux constats sont « le même » avant et après s'ils portent sur la même règle et le même élément ;
// les nombres (identifiants de dossier, de champ) changent d'un jeu à l'autre.
export const cle = (c) => [c.critere, c.regle, String(c.selecteur ?? '').replace(/\d+/g, 'N')].join('|');

// ---- Dans la page : inventaire (ce qui rend un critère applicable) et contrôles tirés des défauts du dépôt ----
const RELEVER = (horsPage) => {
  const constats = [];
  const hors = (el) => horsPage.some((s) => el.closest(s));
  const tous = (sel) => [...document.querySelectorAll(sel)].filter((el) => !hors(el));
  const selecteur = (el) => (el.id ? `#${el.id}` : el.tagName.toLowerCase() + (typeof el.className === 'string' && el.className.trim() ? '.' + el.className.trim().split(/\s+/).slice(0, 2).join('.') : ''));
  const ajout = (critere, regle, niveau, message, el, extrait) => constats.push({
    critere, regle, niveau, message, selecteur: el ? selecteur(el) : null, extrait: extrait ?? (el ? el.outerHTML.replace(/\s+/g, ' ').slice(0, 160) : null)
  });
  const visible = (el) => { const r = el.getBoundingClientRect(); const s = getComputedStyle(el); return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none'; };
  const texte = (el) => el.textContent.replace(/\s+/g, ' ').trim();

  const inventaire = {
    images: tous('img, svg, [role=img], input[type=image], area, canvas, object[type^="image"]').length,
    captcha: tous('[class*=captcha i], [id*=captcha i], iframe[src*=captcha i]').length,
    cadres: tous('iframe, frame').length,
    medias: tous('video, audio, object:not([type^="image"]), embed').length,
    tableaux: tous('table, [role=table], [role=grid]').length,
    liens: tous('a[href], [role=link]').length,
    listes: tous('ul, ol, dl, [role=list]').length,
    citations: tous('blockquote, q').length,
    champs: tous('input:not([type=hidden]):not([type=submit]):not([type=button]):not([type=image]), select, textarea, [role=textbox], [role=combobox], [role=listbox], [role=checkbox], [role=radio], [role=switch], [contenteditable=true]').length,
    groupes: tous('fieldset, [role=group], [role=radiogroup], input[type=radio], input[type=checkbox]').length,
    listesDeChoix: tous('select, [role=listbox]').length,
    boutons: tous('button, [role=button], input[type=submit], input[type=button], input[type=image]').length,
    planDuSite: tous('a[href*="plan" i]').filter((a) => /plan du site/i.test(texte(a))).length,
    recherche: tous('[role=search], input[type=search]').length,
    documents: tous('a[href$=".pdf" i], a[href$=".doc" i], a[href$=".docx" i], a[href$=".odt" i], a[href$=".xls" i], a[href$=".xlsx" i], a[href$=".ods" i], a[download]').length,
    mouvement: tous('marquee, blink, video[autoplay]').length + (document.getAnimations?.().filter((a) => a.effect?.getTiming?.().iterations === Infinity && !hors(a.effect.target ?? document.body)).length ?? 0),
    titres: tous('h1,h2,h3,h4,h5,h6,[role=heading]').length,
    regionsLive: tous('[aria-live]:not([aria-live=off]),[role=status],[role=alert],[role=log],output').length
  };

  if (!document.doctype) ajout('8.1', 'doctype', 'NC', 'Page sans type de document (doctype).');
  if (!document.title.trim()) ajout('8.5', 'titre-vide', 'NC', 'Page sans titre (<title> vide).');

  // Titres : un h1, pas de saut de niveau
  const titres = tous('h1,h2,h3,h4,h5,h6,[role=heading]').filter(visible);
  const niveaux = titres.map((h) => Number(h.getAttribute('aria-level') || h.tagName.slice(1)));
  const h1 = niveaux.filter((n) => n === 1).length;
  if (h1 === 0) ajout('9.1', 'h1-absent', 'NC', 'Aucun titre de niveau 1.');
  if (h1 > 1) ajout('9.1', 'h1-multiples', 'AV', `${h1} titres de niveau 1.`);
  niveaux.forEach((n, i) => { if (i && n > niveaux[i - 1] + 1) ajout('9.1', 'saut-de-titre', 'AV', `Saut de niveau de titre h${niveaux[i - 1]} → h${n} : « ${texte(titres[i]).slice(0, 60)} ».`, titres[i]); });

  // Zones : en-tête, contenu principal, pied de page
  if (!tous('main,[role=main]').length) ajout('12.6', 'main-absent', 'NC', 'Pas de zone de contenu principal (main).');
  if (!tous('header,[role=banner]').length) ajout('12.6', 'header-absent', 'AV', 'Pas d’en-tête (header / banner).');
  if (!tous('footer,[role=contentinfo]').length) ajout('12.6', 'footer-absent', 'AV', 'Pas de pied de page (footer / contentinfo).');

  // Liens d'évitement : présents, et leur cible existe
  tous('.fr-skiplinks a[href^="#"]').forEach((a) => {
    const id = decodeURIComponent(a.getAttribute('href').slice(1));
    if (id && !document.getElementById(id)) ajout('12.7', 'evitement-cible', 'NC', `Lien d’évitement vers #${id}, cible absente.`, a);
  });
  if (!tous('.fr-skiplinks a, a[href="#main"], a[href="#contenu"]').length) ajout('12.7', 'evitement-absent', 'AV', 'Aucun lien d’évitement repéré.');

  // Références ARIA vers un id absent : le message prévu (aide, erreur) n'est jamais lu
  tous('[aria-describedby],[aria-labelledby],[aria-controls]').forEach((el) => {
    for (const attr of ['aria-describedby', 'aria-labelledby', 'aria-controls']) {
      for (const id of (el.getAttribute(attr) || '').split(/\s+/).filter(Boolean)) {
        if (!document.getElementById(id)) ajout({ 'aria-controls': '7.1', 'aria-labelledby': '11.1', 'aria-describedby': '8.2' }[attr], `${attr}-pendant`, 'AV', `${attr} pointe vers #${id}, absent de la page.`, el);
      }
    }
  });
  // Une boîte de dialogue ne s'« étend » pas
  tous('[aria-haspopup=dialog][aria-expanded]').forEach((el) => ajout('7.1', 'dialog-expanded', 'AV', `Bouton « ${texte(el).slice(0, 50)} » avec aria-haspopup="dialog" et aria-expanded : attributs en conflit.`, el));
  // Rôle interactif posé sur un élément que le clavier n'atteint pas
  tous('[role=button],[role=link],[role=tab],[role=menuitem],[role=checkbox],[role=radio],[role=switch],[role=option]').forEach((el) => {
    if (!visible(el) || el.matches('a[href],button,input,select,textarea,[tabindex]') || el.closest('[role=listbox],[role=menu],[role=tablist],[role=radiogroup]')) return;
    ajout('7.3', 'role-non-focalisable', 'AV', `Élément role="${el.getAttribute('role')}" sans tabindex : « ${texte(el).slice(0, 50)} », inatteignable au clavier.`, el);
  });

  // Messages d'erreur visibles non reliés à leur champ
  tous('.fr-error-text, .fr-message--error').forEach((msg) => {
    if (!visible(msg)) return;
    const ids = [msg.id, msg.closest('[id]')?.id].filter(Boolean);
    const relie = ids.some((id) => document.querySelector(`[aria-describedby~="${CSS.escape(id)}"],[aria-labelledby~="${CSS.escape(id)}"]`));
    if (!relie) ajout('11.10', 'erreur-non-reliee', 'NC', `Message d’erreur visible, relié à aucun champ (aria-describedby) : « ${texte(msg).slice(0, 80)} ».`, msg);
  });
  // Champ déclaré en erreur sans message relié
  tous('[aria-invalid=true]').forEach((el) => {
    if (!visible(el)) return;
    const ids = (el.getAttribute('aria-describedby') || '').split(/\s+/).filter(Boolean);
    if (!ids.some((id) => document.getElementById(id)?.textContent.trim())) ajout('11.10', 'invalide-sans-message', 'AV', 'Champ aria-invalid="true" sans message relié par aria-describedby.', el);
  });

  // Groupes de boutons radio ou de cases sans regroupement nommé (hors sélection de lignes d'un tableau)
  const groupes = {};
  tous('input[type=radio][name], input[type=checkbox][name]').forEach((i) => { (groupes[i.name] ||= []).push(i); });
  Object.values(groupes).filter((g) => g.length > 1 && !g[0].closest('td, th, [role=row]')).forEach((g) => {
    const conteneur = g[0].closest('fieldset, [role=group], [role=radiogroup]');
    const nomme = conteneur && (conteneur.querySelector(':scope > legend')?.textContent.trim() || conteneur.getAttribute('aria-label') || conteneur.getAttribute('aria-labelledby'));
    if (!nomme) ajout('11.6', 'groupe-sans-legende', 'NC', `Groupe de ${g.length} ${g[0].type === 'radio' ? 'boutons radio' : 'cases'} sans légende.`, g[0]);
  });

  // Finalité des champs personnels
  const PERSO = /(^|_|\[)(email|mail|nom|prenom|first_name|last_name|telephone|phone|tel|adresse|address|postal|code_postal|ville|city|birth|naissance)(\]|_|$)/i;
  tous('input:not([type=hidden]):not([type=checkbox]):not([type=radio])').forEach((i) => {
    if (PERSO.test(i.name || i.id || '') && !i.getAttribute('autocomplete')) ajout('11.13', 'autocomplete-absent', 'AV', `Champ personnel « ${i.name || i.id} » sans autocomplete.`, i);
  });

  // Liens : intitulé ambigu, nouvelle fenêtre non signalée
  const AMBIGU = /^(ici|cliquez ici|cliquer ici|en savoir plus|lire la suite|plus|voir|voir plus|lien|>|»|→)$/i;
  const nomDe = (el) => (el.getAttribute('aria-label') || el.textContent).replace(/\s+/g, ' ').trim();
  tous('a[href]').forEach((a) => {
    if (!visible(a)) return;
    const nom = nomDe(a);
    if (AMBIGU.test(nom) && !a.getAttribute('aria-label') && !a.title) ajout('6.1', 'lien-ambigu', 'AV', `Lien « ${nom} » ambigu hors contexte.`, a);
    if (a.target === '_blank' && !/nouvel(le)? (fenêtre|onglet)|new (window|tab)/i.test(`${a.title} ${a.getAttribute('aria-label') || ''} ${a.textContent}`)) {
      ajout('13.2', 'nouvelle-fenetre', 'AV', `Lien « ${nom.slice(0, 60)} » ouvert dans une nouvelle fenêtre sans le dire.`, a, `${nom.slice(0, 60)} → ${a.getAttribute('href').slice(0, 80)}`);
    }
  });
  // Même intitulé pour des cibles différentes
  const parNom = {};
  tous('a[href], button').forEach((el) => {
    if (!visible(el) || el.closest('[aria-hidden=true]')) return;
    const nom = nomDe(el); if (!nom || nom.length < 2) return;
    const url = el.tagName === 'A' ? new URL(el.getAttribute('href'), location.href) : null;
    const cible = url ? url.pathname + url.hash : `bouton:${el.getAttribute('form') || el.closest('form')?.action || el.dataset.action || el.getAttribute('aria-controls') || ''}`;
    (parNom[`${el.tagName}|${nom}`] ||= new Set()).add(cible);
  });
  for (const [k, cibles] of Object.entries(parNom)) {
    const [tag, nom] = k.split('|');
    if (cibles.size > 1) constats.push({ critere: tag === 'A' ? '6.1' : '11.9', regle: 'meme-intitule', niveau: 'AV', selecteur: `${tag.toLowerCase()}:${nom.slice(0, 40)}`,
      message: `${cibles.size} ${tag === 'A' ? 'liens' : 'boutons'} « ${nom.slice(0, 60)} » vers des cibles différentes : intitulés à distinguer.`, extrait: [...cibles].slice(0, 4).join(' · ') });
  }

  // Tableaux : de données sans titre ; de présentation avec des éléments de tableau de données
  tous('table').forEach((t) => {
    const presentation = ['presentation', 'none'].includes(t.getAttribute('role'));
    if (presentation && t.querySelector('th, caption, [scope], [headers]')) ajout('5.8', 'presentation-avec-th', 'NC', 'Tableau de présentation portant th, caption, scope ou headers.', t);
    if (!presentation && t.querySelector('th') && !t.querySelector('caption') && !t.getAttribute('aria-label') && !t.getAttribute('aria-labelledby')) ajout('5.4', 'tableau-sans-titre', 'AV', 'Tableau de données sans titre (caption ou aria-label).', t);
  });

  // Images vectorielles ni masquées ni nommées : décoratives ou porteuses d'information, à trancher
  tous('svg').forEach((s) => {
    if (!visible(s) || s.closest('[aria-hidden=true]') || s.getAttribute('role') === 'img' || s.getAttribute('aria-label') || s.querySelector('title')) return;
    ajout('1.2', 'svg-ni-masque-ni-nomme', 'AV', 'Image svg ni masquée (aria-hidden) ni nommée.', s);
  });
  // Balises détournées pour la présentation
  tous('p').forEach((p) => { if (visible(p) && !p.textContent.trim() && !p.querySelector('img,svg,input,button,iframe')) ajout('8.9', 'paragraphe-vide', 'AV', 'Paragraphe vide, utilisé pour espacer.', p); });
  tous('br + br').forEach((b) => { if (b.previousSibling?.nodeName === 'BR') ajout('8.9', 'br-en-serie', 'AV', 'Suite de <br> utilisée pour espacer.', b.parentElement); });

  return { inventaire, constats };
};

// Contrôle la page dans son état courant : axe-core, puis les contrôles ci-dessus.
export async function controlerPage(page) {
  const url = new URL(page.url());
  // Chaîne évaluée par le protocole du navigateur : la politique de sécurité de la page ne s'y applique pas.
  if (!await page.evaluate(() => !!window.axe)) await page.evaluate(axe());
  const violations = await page.evaluate((horsPage) => window.axe.run({ exclude: horsPage.map((s) => [s]) },
    { runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa', 'best-practice'] } })
    .then((r) => r.violations.map((v) => ({ id: v.id, impact: v.impact, aide: v.help, noeuds: v.nodes.slice(0, 20).map((n) => ({ cible: n.target.join(' '), html: n.html.replace(/\s+/g, ' ').slice(0, 160) })) }))), HORS_PAGE);
  const constats = violations.flatMap((v) => v.noeuds.map((n) => ({
    critere: AXE_RGAA[v.id] ?? 'axe', regle: `axe:${v.id}`, niveau: v.impact === 'minor' ? 'AV' : 'NC', message: `axe ${v.id} (${v.impact}) : ${v.aide}`, selecteur: n.cible, extrait: n.html
  })));
  const { inventaire, constats: dom } = await page.evaluate(RELEVER, HORS_PAGE);
  return { page: url.pathname + url.search, titre: await page.title(), inventaire, constats: [...constats, ...dom] };
}

// ---- Annonces et focus pendant une action (script injecté dans chaque page) ----
// Une région live insérée déjà remplie n'est souvent pas lue (#14225) ; une région existante mise à jour l'est.
export const ESPION = () => {
  if (window.top !== window) return;
  window.__a11y = { live: [], natif: [], focus: 0, navigation: 0 };
  const outil = (n) => (n.nodeType === 1 ? n : n.parentElement)?.closest('#recette-host, [data-recette-outil], [aria-hidden=true]');
  const LIVE = '[aria-live]:not([aria-live=off]),[role=status],[role=alert],[role=log]';
  // Validation native : le navigateur émet « invalid » sur chaque champ refusé à la soumission.
  document.addEventListener('invalid', (e) => window.__a11y.natif.push(e.target.validationMessage), true);
  document.addEventListener('focusin', (e) => { window.__a11y.focus += 1; window.__a11yDernier = e.target; }, true);
  document.addEventListener('turbo:load', () => { window.__a11y.navigation += 1; });
  const noter = (type, r) => {
    const t = r.textContent.replace(/\s+/g, ' ').trim();
    if (t && !outil(r)) window.__a11y.live.push({ type, id: r.id || null, nature: r.getAttribute('role') ?? `aria-live=${r.getAttribute('aria-live')}`, texte: t.slice(0, 200), t: Date.now() });
  };
  const demarrer = () => new MutationObserver((muts) => {
    for (const m of muts) {
      const inserees = new Set();
      for (const n of m.addedNodes) {
        if (n.nodeType !== 1) continue;
        for (const r of [n, ...n.querySelectorAll(LIVE)].filter((x) => x.matches(LIVE))) { inserees.add(r); noter('inseree', r); }
      }
      const r = (m.target.nodeType === 1 ? m.target : m.target.parentElement)?.closest(LIVE);
      if (r && !inserees.has(r)) noter('maj', r);
    }
  }).observe(document.documentElement, { subtree: true, childList: true, characterData: true });
  if (document.documentElement) demarrer(); else document.addEventListener('DOMContentLoaded', demarrer);
};

// À appeler avant l'action d'un critère : remet le relevé à zéro, rend l'élément qui a le focus.
export const debutAction = (page) => page.evaluate(() => {
  if (window.__a11y) Object.assign(window.__a11y, { live: [], natif: [], focus: 0, navigation: 0 });
  const el = document.activeElement;
  return !el || el === document.body || el === document.documentElement ? null : el.outerHTML.replace(/\s+/g, ' ').slice(0, 120);
}).catch(() => null);

// À appeler après l'action (et son délai d'écoute) : ce que la page a envoyé au lecteur d'écran, et où est le focus.
export async function finAction(page, focusAvant) {
  const r = await page.evaluate(() => {
    const el = document.activeElement;
    const dernier = window.__a11yDernier;
    return { ...(window.__a11y ?? { live: [], natif: [], focus: 0, navigation: 0 }),
      // L'élément qui avait le focus a été retiré de la page (remplacé par Turbo, modale fermée) sans que le focus soit replacé.
      retire: dernier && !dernier.isConnected ? dernier.outerHTML.replace(/\s+/g, ' ').slice(0, 120) : null,
      focusApres: !el || el === document.body || el === document.documentElement ? null : el.outerHTML.replace(/\s+/g, ' ').slice(0, 120) };
  })
    .catch(() => ({ live: [], natif: [], focus: 0, navigation: 0, focusApres: null }));
  const constats = [];
  // Une même région relevée plusieurs fois (mutations en rafale) : on garde son dernier texte.
  const dernier = new Map(); for (const l of r.live) dernier.set(`${l.type}|${l.id}|${l.texte}`, l);
  const live = [...dernier.values()];
  for (const l of live.filter((x) => x.type === 'inseree')) {
    constats.push({ critere: '7.5', regle: 'region-live-inseree-remplie', niveau: 'AV', selecteur: l.id ? `#${l.id}` : l.nature,
      message: `Région live (${l.nature}) insérée déjà remplie, souvent non lue : « ${l.texte.slice(0, 100)} ».`, extrait: l.texte.slice(0, 160) });
  }
  if (r.natif.length) constats.push({ critere: '11.10', regle: 'validation-native', niveau: 'AV', selecteur: null, message: `Validation native du navigateur (« ${r.natif[0]} ») : restitution à confirmer au lecteur d’écran.`, extrait: r.natif.join(' · ').slice(0, 160) });
  // Sans changement de page, l'élément focalisé a disparu et le focus est retombé sur le document : focus perdu.
  if (!r.focusApres && r.retire && !r.navigation) constats.push({ critere: '7.4', regle: 'focus-perdu', niveau: 'AV', selecteur: null, message: 'Le focus est perdu après l’action : l’élément qui l’avait a été retiré de la page, le focus retombe sur le document.', extrait: r.retire });
  return { live, natif: r.natif, focusAvant, focusApres: r.focusApres, navigation: r.navigation > 0, constats };
}

// ---- Parcours au clavier d'une page : pièges, focus visible, ordre, éléments sans nom ----
const MARQUER_FOCUS = () => {
  const el = document.activeElement;
  document.querySelectorAll('[data-a11y-focus]').forEach((e) => e.removeAttribute('data-a11y-focus'));
  if (!el || el === document.body || el === document.documentElement || el.closest('#recette-host')) return null;
  el.setAttribute('data-a11y-focus', '');
  const r = el.getBoundingClientRect();
  return {
    tag: el.tagName.toLowerCase(), id: el.id || null,
    rect: { x: Math.round(r.x + scrollX), y: Math.round(r.y + scrollY), w: Math.round(r.width), h: Math.round(r.height) },
    // Case, radio ou interrupteur DSFR : l'input ou son label porte le rendu ; invisible seulement si les deux le sont.
    horsEcran: [r, ...(/^(checkbox|radio)$/.test(el.type) ? [...(el.labels ?? [])].map((l) => l.getBoundingClientRect()) : [])]
      .every((c) => c.width < 2 || c.height < 2 || c.right + scrollX < 0 || c.bottom + scrollY < 0 || c.left + scrollX > document.documentElement.scrollWidth),
    cle: el.dataset.a11yUid ||= String((window.__a11yUid = (window.__a11yUid || 0) + 1)),
    // Un champ date ou heure reçoit un Tab par segment (jj, mm, aaaa) : répétitions normales.
    segments: /^(date|time|datetime-local|month|week)$/.test(el.type) ? 3 : 1
  };
};
const SIGNATURE = (sel) => {
  const el = document.querySelector(sel);
  if (!el) return null;
  const props = ['outline-style', 'outline-width', 'outline-color', 'box-shadow', 'border-color', 'background-color', 'color', 'text-decoration-line'];
  const cibles = [el, el.parentElement, ...(el.labels ? [...el.labels] : [])].filter(Boolean);
  return cibles.flatMap((c) => [null, '::before', '::after'].map((p) => { const s = getComputedStyle(c, p); return props.map((k) => s.getPropertyValue(k)).join('|'); })).join('#');
};
async function infoFocus(page, cdp) {
  const info = await page.evaluate(MARQUER_FOCUS);
  if (!info) return null;
  try {
    const { root } = await cdp.send('DOM.getDocument', { depth: 0 });
    const { nodeId } = await cdp.send('DOM.querySelector', { nodeId: root.nodeId, selector: '[data-a11y-focus]' });
    const { node } = await cdp.send('DOM.describeNode', { nodeId });
    const { nodes } = await cdp.send('Accessibility.getPartialAXTree', { backendNodeId: node.backendNodeId, fetchRelatives: false });
    const ax = nodes.find((n) => !n.ignored) ?? nodes[0];
    info.role = ax?.role?.value ?? ''; info.nom = (ax?.name?.value ?? '').replace(/\s+/g, ' ').trim();
  } catch { info.role = ''; info.nom = ''; }
  info.signature = await page.evaluate(SIGNATURE, '[data-a11y-focus]');
  info.selecteur = info.id ? `#${info.id}` : `${info.tag}:${info.nom.slice(0, 40)}`;
  return info;
}

// Tabule dans la page depuis le haut. `capturer(nom)` : écrit une capture, pour la preuve d'un focus invisible.
export async function parcourirClavier(page, { max = 60, capturer } = {}) {
  const cdp = await page.context().newCDPSession(page);
  const constats = [];
  const constater = (critere, regle, niveau, message, f) => constats.push({ critere, regle, niveau, message, selecteur: f?.selecteur ?? null, extrait: f ? `${f.role || f.tag} « ${f.nom} »` : null, ...(f?.capture ? { capture: f.capture } : {}) });
  await page.evaluate(() => { document.activeElement?.blur?.(); window.scrollTo(0, 0); });
  const arrets = [];
  let precedent = null, repetitions = 0;
  for (let i = 0; i < max; i++) {
    await page.keyboard.press('Tab');
    await pause(60);
    const f = await infoFocus(page, cdp);
    if (!f) break; // le focus a quitté la page : fin du parcours
    if (arrets.length && f.cle === arrets[0].cle) break; // retour au premier élément : boucle complète
    if (precedent && f.cle === precedent.cle) {
      repetitions += 1;
      if (repetitions > f.segments) { constater('12.9', 'piege-clavier', 'NC', `Le focus ne quitte plus « ${f.nom || f.tag} » après ${repetitions + 1} tabulations : piège au clavier.`, f); break; }
      continue;
    }
    repetitions = 0;
    if (arrets.some((a) => a.cle === f.cle)) { constater('12.9', 'boucle-clavier', 'AV', `Le focus revient sur « ${f.nom || f.tag} », déjà parcouru : boucle à vérifier (modale, menu).`, f); break; }
    f.index = arrets.length + 1;
    if (precedent) { // focus visible : style de l'élément précédent, focalisé puis non focalisé
      const apres = await page.evaluate(SIGNATURE, `[data-a11y-index="${precedent.index}"]`).catch(() => null);
      if (apres !== null && apres === precedent.signature) constater('10.7', 'focus-sans-style', 'AV', `Focus sans changement de style sur « ${precedent.nom || precedent.tag} ».`, precedent);
    }
    await page.evaluate((idx) => document.activeElement?.setAttribute('data-a11y-index', String(idx)), f.index);
    if (!f.nom && !['generic', 'none', ''].includes(f.role)) constater(f.role === 'link' ? '6.2' : f.role === 'button' ? '11.9' : '11.1', 'focalisable-sans-nom', 'NC', `Élément focalisable (${f.role}) sans nom accessible.`, f);
    if (f.horsEcran) {
      f.capture = await capturer?.(`clavier-${String(f.index).padStart(3, '0')}`);
      constater('10.7', 'focalisable-invisible', 'NC', `Élément focalisable invisible (${f.rect.w}×${f.rect.h} px) : « ${f.nom || f.tag} » ; le clavier s’y arrête sans rien montrer.`, f);
    }
    // Une remontée vers l'en-tête est le retour normal en début de page.
    if (precedent && f.rect.y > 250 && f.rect.y + 250 < precedent.rect.y && f.rect.x < precedent.rect.x + 50) {
      constater('12.8', 'ordre-remonte', 'AV', `Le focus remonte de « ${precedent.nom || precedent.tag} » à « ${f.nom || f.tag} » : ordre de tabulation à vérifier.`, f);
    }
    arrets.push({ index: f.index, role: f.role, nom: f.nom, cle: f.cle });
    precedent = f;
  }
  await cdp.detach().catch(() => {});
  return { arrets: arrets.map(({ index, role, nom }) => ({ index, role, nom })), complet: arrets.length < max, constats };
}
