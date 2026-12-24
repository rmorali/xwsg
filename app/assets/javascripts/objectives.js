(function () {
  function initObjectivesFilters() {
    const filterGroup = document.getElementById('obj-filter-group');
    const searchInput = document.getElementById('obj-search-input');
    const cards = document.querySelectorAll('.obj-catalog-card');
    const emptyMsg = document.getElementById('obj-empty-filter');

    if (!filterGroup || filterGroup.dataset.initialized === 'true') return;
    filterGroup.dataset.initialized = 'true';

    let activeFilter = 'all';

    function applyFilters() {
      const query = (searchInput ? searchInput.value : '').trim().toLowerCase();
      let visibleCount = 0;

      cards.forEach((card) => {
        const scopeMatch = activeFilter === 'all' || card.dataset.scope === activeFilter;
        const textMatch = !query || (card.dataset.search || '').includes(query);
        const show = scopeMatch && textMatch;

        card.classList.toggle('is-hidden', !show);
        if (show) visibleCount += 1;
      });

      if (emptyMsg) {
        emptyMsg.classList.toggle('is-visible', visibleCount === 0);
      }
    }

    filterGroup.addEventListener('click', (event) => {
      const button = event.target.closest('.obj-filter-btn');
      if (!button) return;

      activeFilter = button.dataset.filter;
      filterGroup.querySelectorAll('.obj-filter-btn').forEach((btn) => {
        btn.classList.toggle('is-selected', btn === button);
      });
      applyFilters();
    });

    if (searchInput) {
      searchInput.addEventListener('input', applyFilters);
    }
  }

  document.addEventListener('DOMContentLoaded', initObjectivesFilters);
  document.addEventListener('turbo:load', initObjectivesFilters);
})();