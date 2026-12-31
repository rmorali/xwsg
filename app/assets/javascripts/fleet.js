function formatCredits(value) {
  return Number(value).toLocaleString('pt-BR');
}

function syncBuildQuantityLock() {
  const unitSelect = document.getElementById('fleet_build_unit');
  const qtyInput   = document.getElementById('fleet_build_quantity');
  if (!unitSelect || !qtyInput) return;

  const selected   = unitSelect.options[unitSelect.selectedIndex];
  const unitType   = selected ? selected.dataset.unitType : '';
  const isSingle   = unitType === 'Facility' || unitType === 'Outpost' || unitType === 'Warrior';

  if (isSingle) {
    qtyInput.value    = 1;
    qtyInput.max      = 1;
    qtyInput.readOnly = true;
  } else {
    qtyInput.removeAttribute('max');
    qtyInput.readOnly = false;
  }
}

function updateBuildPreview() {
  const qtyInput   = document.getElementById('fleet_build_quantity');
  const unitSelect = document.getElementById('fleet_build_unit');
  const submitBtn  = document.getElementById('fleet_build_submit');
  const previewBox = document.getElementById('build-cost-preview');

  if (!qtyInput || !unitSelect || !submitBtn || !previewBox) return;

  syncBuildQuantityLock();

  const unitPriceEl     = document.getElementById('preview-unit-price');
  const totalPriceEl    = document.getElementById('preview-total-price');
  const discountBadgeEl = document.getElementById('preview-discount-badge');
  const timeEl          = document.getElementById('preview-time');
  const balanceEl       = document.getElementById('preview-balance');
  const warningEl       = document.getElementById('preview-warning');
  const squadCredits    = parseInt(previewBox.dataset.squadCredits || '0', 10);

  const option = unitSelect.options[unitSelect.selectedIndex];

  if (!option || !option.value) {
    previewBox.classList.add('is-hidden');
    previewBox.classList.remove('has-discount', 'has-error');
    submitBtn.disabled = false;
    return;
  }

  const baseCredits      = parseInt(option.dataset.baseCredits || '0', 10);
  const effectiveCredits = parseInt(option.dataset.effectiveCredits || '0', 10);
  const discountPct      = parseInt(option.dataset.discountPct || '0', 10);
  const producingTime    = parseInt(option.dataset.producingTime || '0', 10);

  let qty = parseInt(qtyInput.value, 10);
  if (Number.isNaN(qty) || qty < 1) qty = 1;

  const baseTotal  = baseCredits * qty;
  const finalTotal = effectiveCredits * qty;
  const savings    = baseTotal - finalTotal;
  const remaining  = squadCredits - finalTotal;

  if (discountPct > 0 && savings > 0) {
    unitPriceEl.innerHTML =
      `<span class="build-price-strike">${formatCredits(baseCredits)}</span>` +
      `<span class="build-price-discounted">${formatCredits(effectiveCredits)} cr</span>`;
    discountBadgeEl.textContent = `-${discountPct}% (-${formatCredits(savings)} cr)`;
    discountBadgeEl.classList.remove('is-hidden');
  } else {
    unitPriceEl.textContent = `${formatCredits(baseCredits)} cr`;
    discountBadgeEl.classList.add('is-hidden');
  }

  totalPriceEl.textContent = `${formatCredits(finalTotal)} cr`;
  timeEl.textContent = producingTime > 0
    ? `${producingTime} ${producingTime === 1 ? 'turno' : 'turnos'}`
    : 'Imediato';

  previewBox.classList.remove('is-hidden');
  previewBox.classList.toggle('has-discount', discountPct > 0 && remaining >= 0);

  if (remaining < 0) {
    balanceEl.textContent = `${formatCredits(remaining)} cr`;
    balanceEl.classList.remove('build-preview-val--ok');
    balanceEl.classList.add('build-preview-val--err');

    warningEl.textContent = `CRÉDITOS INSUFICIENTES — faltam ${formatCredits(Math.abs(remaining))} cr (saldo atual: ${formatCredits(squadCredits)} cr).`;
    warningEl.classList.remove('is-hidden');
    previewBox.classList.add('has-error');
    submitBtn.disabled = true;
  } else {
    balanceEl.textContent = `${formatCredits(remaining)} cr`;
    balanceEl.classList.remove('build-preview-val--err');
    balanceEl.classList.add('build-preview-val--ok');

    warningEl.classList.add('is-hidden');
    previewBox.classList.remove('has-error');
    submitBtn.disabled = false;
  }
}

document.addEventListener('change', (event) => {
  if (event.target && (event.target.id === 'fleet_build_unit' || event.target.id === 'fleet_build_quantity')) {
    updateBuildPreview();
  }
});

document.addEventListener('input', (event) => {
  if (event.target && event.target.id === 'fleet_build_quantity') {
    updateBuildPreview();
  }
});

['DOMContentLoaded', 'turbo:load', 'turbolinks:load'].forEach((evt) => {
  document.addEventListener(evt, updateBuildPreview);
});