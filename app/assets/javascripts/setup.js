function bindPromptEditor(button) {
  if (button.dataset.bound === "true") return;
  button.dataset.bound = "true";

  const textareaId = button.dataset.textareaId;
  const counterId = button.dataset.counterId;
  const defaultText = button.dataset.defaultPrompt || "";

  const textarea = document.getElementById(textareaId);
  const counter = document.getElementById(counterId);

  if (textarea && counter) {
    textarea.addEventListener("input", () => {
      counter.textContent = `${textarea.value.length} caracteres`;
    });
  }

  if (textarea) {
    button.addEventListener("click", () => {
      if (textarea.value.trim().length > 0 && !window.confirm("Restaurar o texto padrão recomendado?")) {
        return;
      }

      textarea.value = defaultText;

      if (counter) {
        counter.textContent = `${textarea.value.length} caracteres`;
      }

      if (typeof window.refreshParent === "function") {
        window.refreshParent();
      }
    });
  }
}

function bindExternalCombatsStatus() {
  const checkbox = document.getElementById("setup_manual_combats_enabled");
  const statusBadge = document.getElementById("external-combats-status-badge");

  if (!checkbox || !statusBadge || checkbox.dataset.bound === "true") return;
  checkbox.dataset.bound = "true";

  const syncBadge = () => {
    if (checkbox.checked) {
      statusBadge.textContent = "ATIVO";
      statusBadge.classList.remove("setup-section-subtitle--inactive");
      statusBadge.classList.add("setup-section-subtitle--active");
    } else {
      statusBadge.textContent = "DESATIVADO";
      statusBadge.classList.remove("setup-section-subtitle--active");
      statusBadge.classList.add("setup-section-subtitle--inactive");
    }
  };

  checkbox.addEventListener("change", syncBadge);
}

function initSetupTerminal() {
  const terminal = document.querySelector(".setup-terminal-wide");
  if (!terminal) return;

  if (terminal.dataset.pageTitle) {
    document.title = terminal.dataset.pageTitle;
  }

  document.querySelectorAll("[data-prompt-restore]").forEach(bindPromptEditor);
  bindExternalCombatsStatus();
}

document.addEventListener("DOMContentLoaded", initSetupTerminal);
document.addEventListener("turbo:load", initSetupTerminal);