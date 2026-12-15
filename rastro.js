/*! Cópia local do rastro.js (origem: repositório cbmce-aluno-escala).
 * Servida pelo próprio admin-cbmce para que as páginas com login (portal, Ônibus) não
 * carreguem código de outro site: quem altera o script lá não alcança a sessão de admin daqui.
 * Os eventos continuam indo para o mesmo painel de estatísticas (DESTINO abaixo, fixo).
 * Ao atualizar o rastro.js no cbmce-aluno-escala, copie para cá também (mantendo o BASE fixo).
 */
/*! Contador de uso anônimo dos sistemas CBMCE.
 * Uso em qualquer site (uma linha):
 *   <script defer src="https://cbmce-aluno-escala-atgb.vercel.app/rastro.js" data-sistema="checklist"></script>
 *   ou: <script defer src="https://cbmce-aluno-escala-atgb.vercel.app/rastro.js?s=checklist"></script>
 * Registra: acesso (com a página), trocas de página em apps de página única e cliques em elementos com data-estat="nome".
 * Para eventos próprios: window.estat("acao", "baixou_csv")
 * Desligar em testes: ?semestat na URL.
 */
(function () {
  "use strict";
  var script = document.currentScript;
  var SISTEMA = (script && (script.getAttribute("data-sistema") || new URL(script.src).searchParams.get("s"))) || "desconhecido";
  var BASE = "https://cbmce-aluno-escala-atgb.vercel.app"; // fixo: o script é servido daqui, os eventos vão para lá
  var DESTINO = BASE + "/api/evento";
  if (/[?&]semestat\b/.test(location.search) || navigator.webdriver) { window.estat = function () {}; return; }

  function ler(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }
  function gravar(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* sem armazenamento */ } }

  var CHAVE = "cbmce-estat:visitante";
  var visitante = ler(CHAVE);
  var retorno = !!visitante;
  if (!visitante) {
    visitante = (window.crypto && crypto.randomUUID) ? crypto.randomUUID() : (Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 12));
    gravar(CHAVE, visitante);
  }

  var fila = [];
  var timer = null;

  function enviar(extra) {
    var corpo = { s: SISTEMA, v: visitante, ev: fila.splice(0) };
    if (extra) for (var k in extra) corpo[k] = extra[k];
    if (!corpo.ev.length && !corpo.pv) return;
    var dados = JSON.stringify(corpo);
    // text/plain evita a pré-checagem do navegador em envios para outro endereço
    try {
      if (navigator.sendBeacon && navigator.sendBeacon(DESTINO, new Blob([dados], { type: "text/plain" }))) return;
    } catch (e) { /* tenta fetch */ }
    try { fetch(DESTINO, { method: "POST", body: dados, keepalive: true, mode: "cors", headers: { "Content-Type": "text/plain" } }).catch(function () {}); } catch (e) { /* ignora */ }
  }

  function registrar(t, v) {
    if (v == null || v === "") return;
    fila.push({ t: String(t).slice(0, 12), v: String(v).slice(0, 80) });
    clearTimeout(timer);
    if (fila.length >= 20) enviar(); else timer = setTimeout(enviar, 3000);
  }
  window.estat = registrar;

  function pagina() {
    var p = location.pathname.replace(/\/+$/, "") || "/";
    return p.replace(/\/[0-9a-f-]{16,}(?=\/|$)/gi, "/:id").replace(/\/\d+(?=\/|$)/g, "/:n").slice(0, 60);
  }

  var ultimaPag = null;
  function acesso(primeiro) {
    var p = pagina();
    if (p === ultimaPag) return;
    ultimaPag = p;
    if (primeiro) enviar({ pv: true, pag: p, ref: document.referrer || "", retorno: retorno });
    else registrar("pag", p);
  }

  // Apps de página única: conta a troca de página
  ["pushState", "replaceState"].forEach(function (m) {
    var original = history[m];
    if (!original) return;
    history[m] = function () {
      var r = original.apply(this, arguments);
      setTimeout(function () { acesso(false); }, 0);
      return r;
    };
  });
  addEventListener("popstate", function () { acesso(false); });

  // Cliques marcados com data-estat="nome"
  document.addEventListener("click", function (ev) {
    var el = ev.target && ev.target.closest ? ev.target.closest("[data-estat]") : null;
    if (el) registrar("acao", el.getAttribute("data-estat"));
  }, true);

  addEventListener("visibilitychange", function () { if (document.visibilityState === "hidden") enviar(); });
  addEventListener("pagehide", function () { enviar(); });

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", function () { acesso(true); });
  else acesso(true);
})();
