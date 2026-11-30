/* GastroInsight AI · Ajustes para celular: barra superior con título, tablas como tarjetas y barra de cobro fija.
   Solo agrega clases y atributos; la lógica de cada pantalla no cambia. El aspecto lo define static/css/mobile.css. */
(function () {
    "use strict";
    if (document.body.dataset.embed === "1") return;
    const main = document.querySelector("main");
    if (!main) return;
    const norm = (s) => (s || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

    // 1) Barra superior fija: da fondo a los botones flotantes y muestra el título al desplazarse.
    const heading = main.querySelector(".page-header h1, h1");
    const bar = document.createElement("div");
    bar.className = "m-topbar";
    bar.setAttribute("aria-hidden", "true");
    const title = document.createElement("span");
    title.className = "m-topbar-title";
    title.textContent = heading ? heading.textContent.replace(/\s+/g, " ").trim() : "GastroInsight AI";
    bar.appendChild(title);
    document.body.prepend(bar);
    document.body.classList.add("has-m-topbar");
    if (heading && "IntersectionObserver" in window) {
        new IntersectionObserver(([entry]) => {
            bar.classList.toggle("show-title", !entry.isIntersecting && entry.boundingClientRect.top < 0);
        }, { rootMargin: "-60px 0px 0px 0px" }).observe(heading);
    } else {
        bar.classList.add("show-title");
    }

    // 2) Tablas: cada celda recibe la etiqueta de su columna para mostrarse como tarjeta en pantallas angostas.
    function labelTable(table) {
        if (table.dataset.mCards || table.closest(".no-cards, .gi-modal")) return;
        const heads = [...table.querySelectorAll("thead th")];
        if (!heads.length || heads.length > 9) return;
        const labels = heads.map((th) => th.textContent.replace(/\s+/g, " ").trim());
        table.querySelectorAll("tbody tr").forEach((tr) => {
            const cells = [...tr.children];
            if (cells.length === 1 && cells[0].colSpan > 1) { tr.classList.add("m-full-row"); return; }
            cells.forEach((td, i) => {
                if (!labels[i]) return;
                td.dataset.label = labels[i];
                td.dataset.col = norm(labels[i]);
                if (/^[\s—–-]*$/.test(td.textContent) && !td.querySelector("img, svg, canvas, input, select, button, a")) td.classList.add("m-empty");
                const control = td.querySelector("a, button, form");
                if (control && td.textContent.trim() === control.textContent.trim()) td.classList.add("m-cell-action");
            });
        });
        table.dataset.mCards = "1";
        table.classList.add("m-cards");
        if (location.pathname === "/sales/" && labels.some((l) => /estado/i.test(l)) && labels.some((l) => /mesa/i.test(l))) table.classList.add("m-orders");
        if (/^\/sales\/\d+\/$/.test(location.pathname)) table.classList.add("m-items");
    }
    const scan = () => main.querySelectorAll("table").forEach(labelTable);
    scan();
    let pending = null;
    new MutationObserver(() => {
        if (pending) return;
        pending = setTimeout(() => { pending = null; scan(); }, 120);
    }).observe(main, { childList: true, subtree: true });

    // 3) Detalle del pedido: el total primero y la barra de cobro fija abajo.
    const summary = main.querySelector(".order-summary .summary-grid");
    if (summary) {
        summary.querySelectorAll(":scope > div").forEach((cell) => {
            const label = cell.querySelector(".summary-label");
            if (label) cell.dataset.field = norm(label.textContent);
        });
    }
    const payForm = [...main.querySelectorAll(".form-actions form")].find((form) => form.querySelector("select[name='payment_method']"));
    if (payForm) {
        const total = main.querySelector(".order-total");
        if (total) {
            const tag = document.createElement("span");
            tag.className = "m-paybar-total";
            tag.innerHTML = `<small>Total</small><strong>${total.textContent.trim()}</strong>`;
            payForm.prepend(tag);
        }
        payForm.classList.add("m-paybar");
        document.body.classList.add("has-m-paybar");
    }
})();
