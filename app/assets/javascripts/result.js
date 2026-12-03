function parseUnitCount(input) {
  if (!input) return 0;
  const parsed = parseInt(input.value, 10);
  return Number.isNaN(parsed) || parsed < 0 ? 0 : parsed;
}

function evaluateCombatRow(row) {
  const maxQty = parseInt(row.dataset.quantity || "0", 10);
  const blastedInput = row.querySelector('[data-role="blasted"]');
  const fledInput = row.querySelector('[data-role="fled"]');
  const capturedInput = row.querySelector('[data-role="captured"]');
  const captorSelect = row.querySelector('[data-role="captor"]');
  const survivorsBadge = row.querySelector('[data-role="survivors"]');

  if (!blastedInput || !capturedInput) {
    return { valid: true };
  }

  const blasted = parseUnitCount(blastedInput);
  const fled = parseUnitCount(fledInput);
  const captured = parseUnitCount(capturedInput);
  const totalCasualties = blasted + fled + captured;
  const remaining = maxQty - totalCasualties;

  const exceedsQuantity = totalCasualties > maxQty;
  const missingCaptor = captured > 0 && captorSelect && !captorSelect.value;

  row.classList.toggle("combat-unit-row--invalid", exceedsQuantity);

  if (captorSelect) {
    captorSelect.classList.toggle("combat-captor-select--inactive", captured === 0);
    captorSelect.classList.toggle("combat-captor-select--missing", missingCaptor);
  }

  if (survivorsBadge) {
    if (exceedsQuantity) {
      survivorsBadge.textContent = `EXCEDE (${totalCasualties}/${maxQty})`;
      survivorsBadge.classList.add("combat-row-survivors--invalid");
      survivorsBadge.classList.remove("combat-row-survivors--zero");
    } else {
      survivorsBadge.textContent = `${remaining}/${maxQty}`;
      survivorsBadge.classList.remove("combat-row-survivors--invalid");
      survivorsBadge.classList.toggle("combat-row-survivors--zero", remaining === 0);
    }
  }

  return {
    valid: !exceedsQuantity && !missingCaptor,
    exceedsQuantity,
    missingCaptor
  };
}

function bindCombatForm(form) {
  if (form.dataset.bound === "true") return;
  form.dataset.bound = "true";

  const rows = Array.from(form.querySelectorAll(".combat-unit-row"));
  const warningEl = form.querySelector('[data-form-warning="true"]');

  const syncFormState = () => {
    let hasExceeded = false;
    let hasMissingCaptor = false;

    rows.forEach((row) => {
      const status = evaluateCombatRow(row);
      if (status.exceedsQuantity) hasExceeded = true;
      if (status.missingCaptor) hasMissingCaptor = true;
    });

    if (warningEl) {
      if (hasExceeded) {
        warningEl.textContent = "Soma de baixas excede o total da unidade.";
        warningEl.hidden = false;
      } else if (hasMissingCaptor) {
        warningEl.textContent = "Selecione a facção capturadora.";
        warningEl.hidden = false;
      } else {
        warningEl.textContent = "";
        warningEl.hidden = true;
      }
    }

    return !hasExceeded && !hasMissingCaptor;
  };

  rows.forEach((row) => {
    row.querySelectorAll("input, select").forEach((field) => {
      field.addEventListener("input", syncFormState);
      field.addEventListener("change", syncFormState);
    });
  });

  form.addEventListener("submit", (event) => {
    if (!syncFormState()) {
      event.preventDefault();
    }
  });

  syncFormState();
}

function bindStrategyCounters(root) {
  root.querySelectorAll('[data-strategy-textarea="true"]').forEach((textarea) => {
    if (textarea.dataset.bound === "true") return;
    textarea.dataset.bound = "true";

    const card = textarea.closest(".commander-log-card");
    const counter = card ? card.querySelector('[data-char-counter="true"]') : null;
    const maxLen = parseInt(textarea.getAttribute("maxlength") || "1500", 10);

    if (counter) {
      textarea.addEventListener("input", () => {
        counter.textContent = `${textarea.value.length} / ${maxLen}`;
      });
    }
  });
}

function initCombatResultsTerminal() {
  const terminal = document.querySelector(".combat-terminal-container, .planet-combats-terminal");
  if (!terminal) return;

  if (terminal.dataset.refreshParent === "true" && typeof window.refreshParent === "function") {
    window.refreshParent();
  }

  if (terminal.dataset.pageTitle) {
    document.title = terminal.dataset.pageTitle;
  }

  terminal.querySelectorAll(".combat-results-form").forEach(bindCombatForm);
  bindStrategyCounters(terminal);
}

document.addEventListener("DOMContentLoaded", initCombatResultsTerminal);
document.addEventListener("turbo:load", initCombatResultsTerminal);