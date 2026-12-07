// ADMIN CBMCE — Ônibus: leitura de mensagens do WhatsApp (texto copiado ou print lido por OCR).
// Transforma conversas como
//   [12:58, 02/12/2026] Sgt Andreivy: amanhã - 10:00 hs
//   [12:58, 02/12/2026] Sgt Andreivy: tp 15 levar terceirizados ao clube dos sub e sgt francisco sá
// em solicitações (datas, horários, viatura, condutor, solicitante, local, finalidade).
// É heurístico: tudo passa pela conferência do operador antes de gravar.
(function (root) {
  'use strict';

  const semAcento = (s) => String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '');
  const norm = (s) => semAcento(s).toLowerCase();
  const compacto = (s) => norm(s).replace(/[^a-z0-9]/g, '');
  const pad = (n) => String(n).padStart(2, '0');
  const iso = (d) => d.getUTCFullYear() + '-' + pad(d.getUTCMonth() + 1) + '-' + pad(d.getUTCDate());
  const mkDate = (y, m, d) => new Date(Date.UTC(y, m - 1, d, 12));
  const addDias = (d, n) => { const x = new Date(d.getTime()); x.setUTCDate(x.getUTCDate() + n); return x; };
  const isoParaDate = (s) => { const [y, m, d] = s.split('-').map(Number); return mkDate(y, m, d); };

  function lev(a, b) {
    if (a === b) return 0;
    const m = a.length, n = b.length; if (!m || !n) return m || n;
    let prev = Array.from({ length: n + 1 }, (_, i) => i);
    for (let i = 1; i <= m; i++) {
      const cur = [i];
      for (let j = 1; j <= n; j++) cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = cur;
    }
    return prev[n];
  }
  // Nomes parecidos (erros de digitação: pititinga x pititnga).
  function parecido(a, b) {
    a = compacto(a); b = compacto(b);
    if (!a || !b) return false;
    if (a === b) return true;
    const lim = Math.min(a.length, b.length) >= 6 ? 2 : (Math.min(a.length, b.length) >= 4 ? 1 : 0);
    return lev(a, b) <= lim;
  }

  function titulo(s) {
    const minus = new Set(['de', 'da', 'do', 'das', 'dos', 'e', 'a', 'o', 'ao', 'no', 'na', 'em', 'para']);
    return String(s).toLowerCase().split(/\s+/).filter(Boolean)
      .map((w, i) => (i && minus.has(w)) ? w : w.charAt(0).toUpperCase() + w.slice(1)).join(' ');
  }
  // Mantém o texto como veio, só arruma TUDO MAIÚSCULO e a primeira letra.
  function arrumar(s) {
    s = String(s || '').replace(/\s+/g, ' ').replace(/^[\s\-–—:;,.]+|[\s\-–—:;,]+$/g, '').trim();
    if (!s) return '';
    if (s === s.toUpperCase() && /[A-ZÀ-Ú]{3}/.test(s)) s = titulo(s);
    return s.charAt(0).toUpperCase() + s.slice(1);
  }

  // ---------------- 1) separar mensagens ----------------
  // Formatos: "[12:58, 02/12/2026] Nome: texto" (WhatsApp Web/PC) e "02/12/2026 12:58 - Nome: texto" (exportação Android).
  const RE_CAB = [
    /^\s*\[(\d{1,2}):(\d{2})(?::\d{2})?,\s*(\d{1,2})\/(\d{1,2})\/(\d{2,4})\]\s*([^:]{1,60}):\s?(.*)$/,
    /^\s*(\d{1,2})\/(\d{1,2})\/(\d{2,4}),?\s+(\d{1,2}):(\d{2})\s*[-–]\s*([^:]{1,60}):\s?(.*)$/,
  ];
  // Linhas de separador de data dos prints: "2 de dezembro de 2026", "02/12/2026", "HOJE", "ONTEM", "sexta-feira".
  const MESES = ['janeiro', 'fevereiro', 'marco', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  function separadorData(t, ref) {
    const n = norm(t).replace(/[^a-z0-9/ ]/g, ' ').replace(/\s+/g, ' ').trim();
    let m = n.match(/^(\d{1,2}) de ([a-z]+)(?: de (\d{4}))?$/);
    if (m && MESES.indexOf(m[2]) >= 0) return iso(mkDate(m[3] ? +m[3] : isoParaDate(ref).getUTCFullYear(), MESES.indexOf(m[2]) + 1, +m[1]));
    m = n.match(/^(\d{1,2})\/(\d{1,2})\/(\d{2,4})$/);
    if (m) return iso(mkDate(+m[3] < 100 ? +m[3] + 2000 : +m[3], +m[2], +m[1]));
    if (n === 'hoje') return ref;
    if (n === 'ontem') return iso(addDias(isoParaDate(ref), -1));
    return null;
  }
  function separarMensagens(texto, refISO) {
    const msgs = [];
    let ref = refISO;
    const linhas = String(texto || '').replace(/\r/g, '').split('\n');
    for (const linha of linhas) {
      let m = linha.match(RE_CAB[0]), cab = null;
      if (m) cab = { h: +m[1], mi: +m[2], d: +m[3], mo: +m[4], y: +m[5], nome: m[6], txt: m[7] };
      else if ((m = linha.match(RE_CAB[1]))) cab = { d: +m[1], mo: +m[2], y: +m[3], h: +m[4], mi: +m[5], nome: m[6], txt: m[7] };
      if (cab) {
        if (cab.y < 100) cab.y += 2000;
        msgs.push({ data: iso(mkDate(cab.y, cab.mo, cab.d)), hora: pad(cab.h) + ':' + pad(cab.mi), autor: cab.nome.trim(), texto: cab.txt.trim(), cabecalho: true });
      } else if (linha.trim()) {
        const t = linha.trim();
        const sep = separadorData(t, ref);
        if (sep) { ref = sep; const u = msgs[msgs.length - 1]; if (u) u.fechada = true; continue; }
        // Sem cabeçalho (print/OCR ou texto solto): cada linha é uma mensagem; a hora do balão no fim é descartada.
        const limpo = t.replace(/\s+\d{1,2}:\d{2}\s*(?:[✓✔√vV]{1,2})?\s*$/, '').trim();
        const ultima = msgs[msgs.length - 1];
        if (ultima && ultima.cabecalho && !ultima.fechada) ultima.texto += '\n' + limpo; // continuação da mesma mensagem
        else msgs.push({ data: ref, hora: '', autor: '', texto: limpo, cabecalho: false });
      } else {
        const ultima = msgs[msgs.length - 1];
        if (ultima && !ultima.cabecalho) ultima.fechada = true;
      }
    }
    return msgs.filter((m) => m.texto && !/^<m[ií]dia oculta>|^mensagem apagada|^this message was deleted/i.test(m.texto));
  }

  // ---------------- 2) datas ----------------
  const DIAS_SEMANA = { domingo: 0, segunda: 1, terca: 2, quarta: 3, quinta: 4, sexta: 5, sabado: 6 };
  function diaDoMes(dia, mes, ano, ref) {
    // "dia 11" sem mês: mesmo mês da mensagem; se ficar mais de 20 dias no passado, é o mês seguinte.
    let d = mkDate(ano || ref.getUTCFullYear(), mes || (ref.getUTCMonth() + 1), dia);
    if (!mes && (ref - d) / 864e5 > 20) d = mkDate(ref.getUTCFullYear(), ref.getUTCMonth() + 2, dia);
    if (mes && !ano && (ref - d) / 864e5 > 200) d = mkDate(ref.getUTCFullYear() + 1, mes, dia);
    if (d.getUTCDate() !== dia) return null;
    return d;
  }
  // Devolve { datas: [iso...], trechos: [[ini,fim]...] } — explícitas têm prioridade sobre "amanhã/ontem/sábado".
  function lerDatas(t, refISO) {
    const ref = isoParaDate(refISO), n = norm(t);
    const out = [], trechos = [];
    let m;
    // intervalo "dias 10 a 12" / "de 10 a 12/12"
    const reInt = /\b(?:dias|de|do\s+dia)\s+(\d{1,2})(?:[./](\d{1,2}))?\s+(?:a|ate)\s+(?:o\s+(?:dia\s+)?|dia\s+)?(\d{1,2})(?:[./](\d{1,2}))?\b/g;
    while ((m = reInt.exec(n))) {
      const mes2 = m[4] ? +m[4] : (m[2] ? +m[2] : 0);
      const a = diaDoMes(+m[1], m[2] ? +m[2] : mes2, 0, ref), b = diaDoMes(+m[3], mes2, 0, ref);
      if (a && b && b >= a && (b - a) / 864e5 <= 31) { for (let d = a; d <= b; d = addDias(d, 1)) out.push(iso(d)); trechos.push([m.index, m.index + m[0].length]); }
    }
    // "dia 05", "dias 10 e 11", "dia 02.12", "02/12", "02/12/2026"
    const reDia = /\bdias?\s+((?:\d{1,2}(?:[./]\d{1,2}(?:[./]\d{2,4})?)?\s*(?:,|e)\s*)*\d{1,2}(?:[./]\d{1,2}(?:[./]\d{2,4})?)?)\b/g;
    while ((m = reDia.exec(n))) {
      if (trechos.some(([i, f]) => m.index < f && m.index + m[0].length > i)) continue;
      for (const p of m[1].split(/\s*(?:,|e)\s*/)) {
        const q = p.split(/[./]/).map(Number);
        const d = diaDoMes(q[0], q[1] || 0, q[2] ? (q[2] < 100 ? q[2] + 2000 : q[2]) : 0, ref);
        if (d) out.push(iso(d));
      }
      trechos.push([m.index, m.index + m[0].length]);
    }
    const reNum = /(?<![\d:])(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?![\d:])/g;
    while ((m = reNum.exec(n))) {
      if (trechos.some(([i, f]) => m.index < f && m.index + m[0].length > i)) continue;
      const ano = m[3] ? (+m[3] < 100 ? +m[3] + 2000 : +m[3]) : 0;
      const d = +m[2] <= 12 ? diaDoMes(+m[1], +m[2], ano, ref) : null;
      if (d) { out.push(iso(d)); trechos.push([m.index, m.index + m[0].length]); }
    }
    const explicitas = out.length;
    // relativas e dias da semana
    const rel = [[/\bdepois de amanha\b/g, 2], [/\bamanha\b/g, 1], [/\bhoje\b/g, 0], [/\bontem\b/g, -1], [/\banteontem\b/g, -2]];
    for (const [re, k] of rel) {
      while ((m = re.exec(n))) {
        if (trechos.some(([i, f]) => m.index < f && m.index + m[0].length > i)) continue;
        if (!explicitas) out.push(iso(addDias(ref, k)));
        trechos.push([m.index, m.index + m[0].length]);
      }
    }
    const reSem = /\b(domingo|segunda|terca|quarta|quinta|sexta|sabado)(?:[\s-]*feira)?\b/g;
    while ((m = reSem.exec(n))) {
      const alvo = DIAS_SEMANA[m[1]];
      if (!explicitas && out.length === 0) { let k = (alvo - ref.getUTCDay() + 7) % 7; out.push(iso(addDias(ref, k))); }
      trechos.push([m.index, m.index + m[0].length]);
    }
    return { datas: [...new Set(out)].sort(), trechos };
  }

  // ---------------- 3) horários ----------------
  function lerHoras(n) {
    const achados = [];
    const add = (i, f, h, mi) => { if (h > 23 || mi > 59) return; if (achados.some((a) => i < a.f && f > a.i)) return; achados.push({ i, f, v: pad(h) + ':' + pad(mi) }); };
    let m;
    const r1 = /\b(\d{1,2})\s*[:h]\s*(\d{2})\s*(?:hs?|hrs?|horas)?\b(?:\s*da\s+(m\w*nh\w*|tarde|noite))?/g;
    while ((m = r1.exec(n))) { let h = +m[1]; if (m[3] && !/^m/.test(m[3]) && h < 12) h += 12; add(m.index, m.index + m[0].length, h, +m[2]); }
    const r2 = /\b(\d{1,2})\s*(?:h\s*)?(?:da|de)\s+(m\w*nh\w*|tarde|noite)\b/g;
    while ((m = r2.exec(n))) { let h = +m[1]; if (!/^m/.test(m[2]) && h < 12) h += 12; add(m.index, m.index + m[0].length, h, 0); }
    const r3 = /\b(\d{1,2})\s*(?:hs|hrs?|horas|h)\b/g;
    while ((m = r3.exec(n))) add(m.index, m.index + m[0].length, +m[1], 0);
    achados.sort((a, b) => a.i - b.i);
    return achados;
  }

  // ---------------- 4) viatura ----------------
  function lerViatura(n, viaturas) {
    const comp = ' ' + n.replace(/[^a-z0-9]+/g, ' ') + ' ';
    for (const v of viaturas || []) {
      const p = norm(v.prefixo || '').replace(/[^a-z0-9]+/g, ' ').trim();
      if (!p) continue;
      const rx = new RegExp('(?:^|\\s)' + p.split(' ').join('\\s*') + '(?=\\s)');
      if (rx.test(comp)) return { id: v.id, nome: v.prefixo, trecho: null };
    }
    const m = n.match(/\b(?:vtr\.?\s*|viatura\s*)?(tp|on|onibus|micro|mic|abts|abt|ab|ur|asa|vtr)[\s-]*(\d{1,3})\b/);
    if (m) {
      const sigla = m[1] === 'onibus' ? 'ÔN' : m[1].toUpperCase();
      const nome = sigla + ' ' + m[2];
      const igual = (viaturas || []).find((v) => compacto(v.prefixo) === compacto(nome));
      return { id: igual ? igual.id : '', nome: igual ? igual.prefixo : nome, trecho: [m.index, m.index + m[0].length] };
    }
    return null;
  }

  // ---------------- 5) pessoas ----------------
  const POSTO_COND = '(cabo|cb|soldado|sd)';
  const POSTO_SOLIC = '(sargento|sgt|1o\\s*sgt|2o\\s*sgt|3o\\s*sgt|subtenente|sub\\s*ten|st|tenente|ten|ten\\s*cel|tc|capitao|cap|major|maj|coronel|cel|aspirante|asp|cadete|cad)';
  const PARADA = new Set(['de', 'da', 'do', 'das', 'dos', 'e', 'a', 'o', 'ao', 'no', 'na', 'tp', 'vtr', 'para', 'com', 'sub', 'ten', 'sgt', 'definir', 'condutor', 'motorista']);
  const ABREV = { cabo: 'Cb', cb: 'Cb', soldado: 'Sd', sd: 'Sd', sargento: 'Sgt', sgt: 'Sgt', subtenente: 'ST', st: 'ST', tenente: 'Ten', ten: 'Ten', tc: 'TC', capitao: 'Cap', cap: 'Cap', major: 'Maj', maj: 'Maj', coronel: 'Cel', cel: 'Cel', aspirante: 'Asp', asp: 'Asp', cadete: 'Cad', cad: 'Cad' };
  const abrev = (p) => { const k = p.replace(/\s+/g, ' '); if (/ten\s*cel/.test(k)) return 'TC'; if (/sub\s*ten/.test(k)) return 'ST'; const o = k.match(/^([123])o\s*sgt/); if (o) return o[1] + 'º Sgt'; return ABREV[k] || titulo(k); };
  function lerPessoa(n, posto) {
    const re = new RegExp('\\b' + posto + '\\.?\\s+(?:([a-z])\\.?\\s+)?([a-z]{3,})\\b', 'g');
    let m;
    while ((m = re.exec(n))) {
      if (PARADA.has(m[3])) continue;
      const nome = abrev(m[1]) + ' ' + (m[2] ? m[2].toUpperCase() + '. ' : '') + titulo(m[3]);
      return { nome, trecho: [m.index, m.index + m[0].length] };
    }
    return null;
  }

  // ---------------- 6) local e finalidade ----------------
  const LUGAR = '(?:clube|quartel|n[a]utico|academia|base|praia|estadio|arena|parque|igreja|escola|colegio|hospital|aeroporto|sede|centro|palacio|auditorio|teatro|ginasio|evento|batalhao|\\d+\\s*o?\\s*bbm|cia\\b|comando|assembleia|shopping|hotel|praca|terminal|rodoviaria|universidade|faculdade|unifor|uece|ufc|secretaria|supesp|sspds|aesp|cfo\\s+em|forum|camara|prefeitura|aterro|lagoa|beach|marina|porto|condominio|residencia|bairro|cidade|municipio)';

  function montar(texto, refISO, autor, cad) {
    texto = String(texto).replace(/\s*\n+\s*/g, ' - ');
    const original = texto;
    let n = norm(texto).replace(/\s+/g, ' ');
    const r = { datas: [], saida: '', chegada: '', viaturaId: '', viatura: '', condutorId: '', condutor: '', solicitante: '', local: '', finalidade: '', ad: {} };
    const apagar = []; // trechos já usados
    const usar = (i, f) => apagar.push([i, f]);

    const dt = lerDatas(n, refISO); r.datas = dt.datas; dt.trechos.forEach(([i, f]) => usar(i, f));
    // "a definir" por campo
    const reAD = /\b((?:destino|local|condutor|motorista|viatura|vtr|onibus|hor[a-z]*|data|dia|solicitante)(?:\s*(?:,|e|\/)\s*(?:destino|local|condutor|motorista|viatura|vtr|onibus|hor[a-z]*|data|dia|solicitante))*)\s*(?:ainda\s+)?(?:a|à|ha)\s+definir\b/g;
    let m;
    while ((m = reAD.exec(n))) {
      const q = m[1];
      if (/destino|local/.test(q)) r.ad.local = true;
      if (/condutor|motorista/.test(q)) r.ad.cond = true;
      if (/viatura|vtr|onibus/.test(q)) r.ad.vtr = true;
      if (/hor/.test(q)) r.ad.horario = true;
      if (/data|dia/.test(q)) r.ad.datas = true;
      if (/solicitante/.test(q)) r.ad.solic = true;
      usar(m.index, m.index + m[0].length);
    }
    const livre = (i, f) => !apagar.some(([a, b]) => i < b && f > a);

    const hs = lerHoras(n).filter((h) => livre(h.i, h.f));
    if (hs[0]) { r.saida = hs[0].v; usar(hs[0].i, hs[0].f); }
    if (hs[1]) { r.chegada = hs[1].v; usar(hs[1].i, hs[1].f); }
    // "até as" / "às" soltos entre horários
    n.replace(/\b(?:ate|as|a)\s+(?:as\s+)?(?=$)/g, '');

    const vt = lerViatura(n, cad.viaturas);
    if (vt) { r.viaturaId = vt.id; r.viatura = vt.nome; if (vt.trecho) usar(...vt.trecho); }

    // local antes das pessoas (evita ler "sgt francisco" de "clube dos sub e sgt francisco sá" como solicitante)
    const reLocal = new RegExp('(?:\\b(?:para\\s+o|para\\s+a|ate\\s+o|ate\\s+a|no|na|nos|nas|ao|aos|a|em)\\s+)?(\\b' + LUGAR + '[^-–—\\n]*?)(?=\\s+(?:para|pra|com|levando)\\s|\\s*[-–—\\n]|\\s+(?:' + POSTO_COND + '|condutor|motorista)\\b|$)', 'g');
    while ((m = reLocal.exec(n))) {
      if (!livre(m.index, m.index + m[0].length)) continue;
      const ini = m.index + m[0].indexOf(m[1]);
      r.local = arrumar(original.replace(/\s+/g, ' ').slice(ini, ini + m[1].length) || m[1]);
      usar(m.index, m.index + m[0].length);
      break;
    }
    // sem palavra de lugar: "viagem a Sobral", "ida para Juazeiro"
    if (!r.local) {
      const rv = /\b(?:viagem|ida|deslocamento|retorno|volta|destino)\s*(?::|a|ao|a|para|pra|ate)\s+(?:o\s+|a\s+)?([a-z][^-–—\n]*?)(?=\s+(?:para|pra|com|levando)\s|\s*[-–—\n]|$)/g;
      while ((m = rv.exec(n))) {
        if (!livre(m.index, m.index + m[0].length) || /^(?:a\s+)?definir/.test(m[1])) continue;
        const ini = m.index + m[0].lastIndexOf(m[1]);
        r.local = arrumar(original.replace(/\s+/g, ' ').slice(ini, ini + m[1].length));
        usar(ini, ini + m[1].length);
        break;
      }
    }
    // condutor: "condutor X", "cabo X", "sd X"
    let cond = null;
    const reCondExp = /\b(?:condutor|motorista)\s*[:\-–]?\s*/g;
    while ((m = reCondExp.exec(n))) {
      const resto = n.slice(m.index + m[0].length);
      if (/^(?:ainda\s+)?a\s+definir/.test(resto)) continue;
      const p = lerPessoa(resto.slice(0, 40), '(' + POSTO_COND.slice(1, -1) + '|' + POSTO_SOLIC.slice(1, -1) + ')');
      if (p && p.trecho[0] === 0) { cond = p; usar(m.index, m.index + m[0].length + p.trecho[1]); break; }
      const s = resto.match(/^([a-z]{3,})\b/);
      if (s && !PARADA.has(s[1])) { cond = { nome: titulo(s[1]) }; usar(m.index, m.index + m[0].length + s[0].length); break; }
    }
    if (!cond) {
      const p = lerPessoa(n, POSTO_COND);
      if (p && livre(...p.trecho)) { cond = p; usar(...p.trecho); }
    }
    if (cond) {
      const igual = (cad.condutores || []).find((c) => parecido(sobrenome(c.nome), sobrenome(cond.nome)));
      r.condutorId = igual ? igual.id : ''; r.condutor = igual ? igual.nome : cond.nome;
    }
    // solicitante: posto + nome no texto; senão, quem mandou a mensagem
    const sp = lerPessoa(n.split('').map((c, i) => livre(i, i + 1) ? c : ' ').join(''), POSTO_SOLIC);
    if (sp) { r.solicitante = sp.nome; usar(...sp.trecho); }
    else if (autor) r.solicitante = autor.trim();
    if (r.solicitante) {
      const igual = (cad.solicitantes || []).find((s) => parecido(sobrenome(s.nome), sobrenome(r.solicitante)));
      if (igual) r.solicitante = igual.nome;
    }

    // finalidade: o que sobrou
    let resto = '';
    const orig = original.replace(/\s+/g, ' ');
    for (let i = 0; i < n.length; i++) resto += livre(i, i + 1) ? (orig[i] || n[i]) : ' ';
    resto = resto
      .replace(/(?:^|\s)(?:miss[\wÀ-ú]{1,3}|objetivo|motivo|finalidade)\s*[:\-–]?\s+/gi, ' ')
      .replace(/\b(?:vtr|viatura|condutor|motorista|hs|hrs|horas|h)\b/gi, ' ')
      .replace(/\b(?:at[eé]|[aà]s|as)\b(?=\s*(?:[-–—,;]|$))/gi, ' ')
      .split(/\s*[-–—\n]+\s*/).map((p) => p.replace(/^[\s,.;:]+|[\s,.;:]+$/g, '').replace(/\s+(?:ao|aos|no|na|nos|nas|para|pra|em|de|do|da|e|a|o|at[eé]|[aà]s)$/i, '').replace(/^(?:e|a|o|as|às|at[eé])\s+/i, '').trim())
      .filter((p) => p.length > 2 && !/^(?:foi|era|ok|obs)\b/i.test(p) && !/^(?:(?:at[eé]|[aà]s|e|a|o|de|da|do|foi|ontem|hoje|amanh[aã])\s*)+$/i.test(p) && /[a-zà-ú]{3}/i.test(p))
      .join(' - ');
    r.finalidade = arrumar(resto).slice(0, 300);

    // achou o valor? então não é "a definir" (ex.: "tp 16 ... ônibus a definir")
    if (r.local) delete r.ad.local; if (r.condutor) delete r.ad.cond; if (r.viatura) delete r.ad.vtr;
    if (r.saida) delete r.ad.horario; if (r.datas.length) delete r.ad.datas;
    // o que não apareceu fica "a definir"
    if (!r.datas.length) r.ad.datas = true;
    if (!r.saida) r.ad.horario = true;
    if (!r.viatura) r.ad.vtr = true;
    if (!r.condutor) r.ad.cond = true;
    if (!r.local) r.ad.local = true;
    if (!r.solicitante) r.ad.solic = true;
    return r;
  }
  function sobrenome(nome) { const p = norm(nome).replace(/\./g, ' ').split(/\s+/).filter((w) => w.length > 2 && !ABREV[w]); return p[p.length - 1] || ''; }

  // ---------------- 7) agrupar mensagens em solicitações ----------------
  // Mensagem com data começa uma solicitação; sem data, completa a anterior (do mesmo autor, até 60 min depois).
  // Mensagem que é só uma data ("dia 01") corrige a data da anterior.
  function minutos(m) { const d = isoParaDate(m.data); const [h, mi] = (m.hora || '00:00').split(':').map(Number); return d / 6e4 + h * 60 + mi; }
  function analisar(texto, opts) {
    opts = opts || {};
    const refISO = opts.ref || iso(new Date(Date.now() - 3 * 3600e3));
    const cad = opts.cadastros || {};
    const msgs = separarMensagens(texto, refISO);
    const grupos = [];
    for (const msg of msgs) {
      const n = norm(msg.texto);
      const dt = lerDatas(n, msg.data);
      const ant = grupos[grupos.length - 1];
      const perto = ant && (!msg.cabecalho || (ant.autor === msg.autor && minutos(msg) - ant.ultimo <= 60));
      let sobra = n; dt.trechos.slice().reverse().forEach(([i, f]) => { sobra = sobra.slice(0, i) + ' ' + sobra.slice(f); });
      const soData = dt.datas.length && !/[a-z0-9]{2,}/.test(sobra.replace(/\b(?:foi|e|era|na|verdade|correcao|corrigindo|desculpa|ops|o|a)\b/g, ''));
      if (soData && ant && perto) { ant.correcaoData = { datas: dt.datas, ref: msg.data }; ant.msgs.push(msg); ant.ultimo = minutos(msg); continue; }
      if (dt.datas.length || !ant || !perto) grupos.push({ autor: msg.autor, ref: msg.data, msgs: [msg], ultimo: minutos(msg) });
      else { ant.msgs.push(msg); ant.ultimo = minutos(msg); }
    }
    const novosCond = [];
    return grupos.map((g) => {
      const txt = g.msgs.map((m) => m.texto).join(' - ');
      const r = montar(txt, g.ref, g.autor, cad);
      if (g.correcaoData) { r.datas = g.correcaoData.datas; delete r.ad.datas; }
      // mesmo condutor novo escrito de jeitos diferentes no mesmo lote
      if (r.condutor && !r.condutorId) {
        const j = novosCond.find((c) => parecido(sobrenome(c), sobrenome(r.condutor)));
        if (j) r.condutor = j; else novosCond.push(r.condutor);
      }
      const p = g.msgs[0];
      r.chave = 'wa:' + compacto((p.autor || '') + p.data + (p.hora || '') + p.texto.slice(0, 40));
      r.origem = g.msgs.map((m) => (m.hora ? '[' + m.data.split('-').reverse().join('/') + ' ' + m.hora + (m.autor ? ' ' + m.autor : '') + '] ' : '') + m.texto).join('\n');
      return r;
    });
  }

  const api = { analisar, separarMensagens, lerDatas, lerHoras, _parecido: parecido };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.OnibusWhats = api;
})(typeof window !== 'undefined' ? window : globalThis);
