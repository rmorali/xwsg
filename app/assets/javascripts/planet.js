function initPlanetCombatsView() {
  const planetTerminal = document.querySelector(".planet-combats-terminal");
  if (!planetTerminal) return;

  if (planetTerminal.dataset.pageTitle) {
    document.title = planetTerminal.dataset.pageTitle;
  }
}

document.addEventListener("DOMContentLoaded", initPlanetCombatsView);
document.addEventListener("turbo:load", initPlanetCombatsView);