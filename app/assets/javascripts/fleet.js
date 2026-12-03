function syncFacilityQuantityLock() {
  const unitSelect = document.getElementById('fleet_build_unit');
  const qtyInput   = document.getElementById('fleet_build_quantity');
  if (!unitSelect || !qtyInput) return;

  const selected   = unitSelect.options[unitSelect.selectedIndex];
  const isFacility = selected && selected.dataset.unitType === 'Facility';

  if (isFacility) {
    qtyInput.value    = 1;
    qtyInput.max      = 1;
    qtyInput.readOnly = true;
  } else {
    qtyInput.removeAttribute('max');
    qtyInput.readOnly = false;
  }
}

document.addEventListener('change', (event) => {
  if (event.target && event.target.id === 'fleet_build_unit') {
    syncFacilityQuantityLock();
  }
});

['DOMContentLoaded', 'turbo:load', 'turbolinks:load'].forEach((evt) => {
  document.addEventListener(evt, syncFacilityQuantityLock);
});