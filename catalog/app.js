(() => {
  "use strict";

  const catalog = window.AUDIT_CATALOG;
  const storageKey = "external-audit-orchestrator.audit-path-overrides.v1";
  const elements = {
    list: document.querySelector("#audit-list"),
    empty: document.querySelector("#empty-state"),
    search: document.querySelector("#search"),
    provider: document.querySelector("#provider-filter"),
    mode: document.querySelector("#mode-filter"),
    enabledOnly: document.querySelector("#enabled-filter"),
    clear: document.querySelector("#clear-filters"),
    registeredCount: document.querySelector("#registered-count"),
    enabledCount: document.querySelector("#enabled-count"),
    visibleCount: document.querySelector("#visible-count"),
    overrideCount: document.querySelector("#override-count"),
    reset: document.querySelector("#reset-overrides"),
    export: document.querySelector("#export-overrides"),
    dialog: document.querySelector("#audit-details"),
    details: document.querySelector("#details-content"),
    version: document.querySelector("#registry-version")
  };

  if (!catalog || !Array.isArray(catalog.audits)) {
    elements.empty.hidden = false;
    elements.empty.querySelector("strong").textContent = "Catalog data is unavailable.";
    elements.empty.querySelector("span").textContent = "Run scripts/export-audit-catalog-data.ps1 -Apply to refresh audits-data.js.";
    return;
  }

  const catalogIds = new Set(catalog.audits.map((audit) => audit.id));

  const state = {
    overrides: readOverrides(),
    search: "",
    provider: "",
    mode: "",
    enabledOnly: false
  };

  function sanitizeOverrides(candidate) {
    if (!candidate || typeof candidate !== "object" || Array.isArray(candidate)) return {};
    return Object.fromEntries(Object.entries(candidate).filter(([id, value]) => {
      return catalogIds.has(id) && (value === "enabled" || value === "disabled");
    }));
  }

  function readOverrides() {
    try {
      const stored = JSON.parse(localStorage.getItem(storageKey) || "{}");
      return sanitizeOverrides(stored);
    } catch {
      return {};
    }
  }

  function saveOverrides() {
    state.overrides = sanitizeOverrides(state.overrides);
    localStorage.setItem(storageKey, JSON.stringify(state.overrides));
  }

  function isEnabled(audit) {
    const override = state.overrides[audit.id];
    if (override === "enabled") return true;
    if (override === "disabled") return false;
    return audit.default_enabled;
  }

  function searchableText(audit) {
    return [
      audit.id, audit.name, audit.mode, audit.path_type, audit.provider,
      audit.service, audit.description, audit.maturity, audit.execution_state,
      audit.entrypoint, audit.docs, ...audit.capabilities, ...audit.tags
    ].join(" ").toLocaleLowerCase();
  }

  function filteredAudits() {
    const query = state.search.trim().toLocaleLowerCase();
    return catalog.audits.filter((audit) => {
      return (!query || searchableText(audit).includes(query)) &&
        (!state.provider || audit.provider === state.provider) &&
        (!state.mode || audit.mode === state.mode) &&
        (!state.enabledOnly || isEnabled(audit));
    });
  }

  function textElement(tag, className, text) {
    const element = document.createElement(tag);
    if (className) element.className = className;
    element.textContent = text;
    return element;
  }

  function createRouteRow(audit) {
    const enabled = isEnabled(audit);
    const row = document.createElement("article");
    row.className = "route-row route-grid";
    row.dataset.enabled = String(enabled);

    row.append(textElement("span", "signal-lamp", ""));

    const nameButton = textElement("button", "route-name", audit.name);
    nameButton.type = "button";
    nameButton.append(textElement("small", "", `${audit.id} · ${audit.path_type}`));
    nameButton.addEventListener("click", () => openDetails(audit));
    row.append(nameButton);

    const provider = textElement("div", "provider-cell", "");
    provider.append(textElement("strong", "", audit.provider), textElement("small", "", audit.service));
    row.append(provider);

    const mode = textElement("div", "mode-cell", "");
    mode.append(textElement("strong", "", audit.mode), textElement("small", "", audit.execution_state));
    row.append(mode);
    row.append(textElement("span", "maturity", audit.maturity));

    const switchLabel = document.createElement("label");
    switchLabel.className = "switch";
    switchLabel.title = `Toggle availability for ${audit.name}`;
    const checkbox = document.createElement("input");
    checkbox.type = "checkbox";
    checkbox.checked = enabled;
    checkbox.setAttribute("aria-label", `Toggle availability for ${audit.name}`);
    checkbox.addEventListener("change", () => {
      state.overrides[audit.id] = checkbox.checked === audit.default_enabled ? undefined : (checkbox.checked ? "enabled" : "disabled");
      if (state.overrides[audit.id] === undefined) delete state.overrides[audit.id];
      saveOverrides();
      if (state.enabledOnly) {
        render();
      } else {
        row.dataset.enabled = String(checkbox.checked);
        updateSummary(filteredAudits().length);
      }
    });
    switchLabel.append(checkbox, textElement("span", "switch__track", ""));
    row.append(switchLabel);
    return row;
  }

  function addDetailPair(list, label, value) {
    const wrapper = document.createElement("div");
    wrapper.append(textElement("dt", "", label), textElement("dd", "", value));
    list.append(wrapper);
  }

  function openDetails(audit) {
    elements.details.replaceChildren();
    const title = textElement("h2", "", audit.name);
    title.id = "details-title";
    elements.details.append(
      textElement("p", "detail-kicker", `${audit.mode} / ${audit.path_type}`),
      title,
      textElement("p", "detail-description", audit.description)
    );
    const grid = document.createElement("dl");
    grid.className = "detail-grid";
    addDetailPair(grid, "Provider", audit.provider);
    addDetailPair(grid, "Service", audit.service);
    addDetailPair(grid, "Maturity", audit.maturity);
    addDetailPair(grid, "Execution", audit.execution_state);
    addDetailPair(grid, "Operator gate", audit.requires_operator_gate ? "Required" : "Not required");
    addDetailPair(grid, "Effective state", isEnabled(audit) ? "Enabled" : "Disabled");
    elements.details.append(grid, textElement("p", "detail-entrypoint", audit.entrypoint));

    elements.details.append(textElement("h3", "", "Capabilities"));
    const capabilities = document.createElement("ul");
    capabilities.className = "chip-list";
    audit.capabilities.forEach((item) => capabilities.append(textElement("li", "", item)));
    elements.details.append(capabilities, textElement("p", "detail-kicker", `Documentation · ${audit.docs}`));
    elements.dialog.showModal();
  }

  function updateSummary(visibleCount) {
    elements.registeredCount.textContent = String(catalog.audits.length).padStart(2, "0");
    elements.enabledCount.textContent = String(catalog.audits.filter(isEnabled).length).padStart(2, "0");
    elements.visibleCount.textContent = String(visibleCount).padStart(2, "0");
    const overrideCount = Object.keys(state.overrides).length;
    elements.overrideCount.textContent = `${overrideCount} override${overrideCount === 1 ? "" : "s"}`;
    elements.version.textContent = catalog.version;
  }

  function render() {
    const visible = filteredAudits();
    elements.list.replaceChildren(...visible.map(createRouteRow));
    elements.empty.hidden = visible.length !== 0;
    updateSummary(visible.length);
  }

  function populateSelect(select, values) {
    values.sort((a, b) => a.localeCompare(b)).forEach((value) => {
      const option = document.createElement("option");
      option.value = value;
      option.textContent = value;
      select.append(option);
    });
  }

  function exportOverrides() {
    state.overrides = sanitizeOverrides(state.overrides);
    const documentBody = { version: 1, overrides: state.overrides };
    const blob = new Blob([`${JSON.stringify(documentBody, null, 2)}\n`], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "audit-paths.json";
    link.click();
    URL.revokeObjectURL(url);
  }

  populateSelect(elements.provider, [...new Set(catalog.audits.map((audit) => audit.provider))]);
  populateSelect(elements.mode, [...new Set(catalog.audits.map((audit) => audit.mode))]);
  elements.search.addEventListener("input", () => { state.search = elements.search.value; render(); });
  elements.provider.addEventListener("change", () => { state.provider = elements.provider.value; render(); });
  elements.mode.addEventListener("change", () => { state.mode = elements.mode.value; render(); });
  elements.enabledOnly.addEventListener("change", () => { state.enabledOnly = elements.enabledOnly.checked; render(); });
  elements.clear.addEventListener("click", () => {
    state.search = "";
    state.provider = "";
    state.mode = "";
    state.enabledOnly = false;
    elements.search.value = "";
    elements.provider.value = "";
    elements.mode.value = "";
    elements.enabledOnly.checked = false;
    render();
  });
  elements.reset.addEventListener("click", () => { state.overrides = {}; saveOverrides(); render(); });
  elements.export.addEventListener("click", exportOverrides);
  render();
})();
