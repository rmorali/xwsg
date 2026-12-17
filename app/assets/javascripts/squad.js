(function () {
  var tacticalModalResizeObserver = null;
  var mapBackgroundSyncInFlight = false;
  var mapBackgroundSyncQueued = false;
  var FLEET_GROUPS_STORAGE_KEY = 'xwsg_expanded_fleet_groups';
  var SVG_NS = 'http://www.w3.org/2000/svg';

  var SECTOR_PALETTE = {
    'NÚCLEO': '#38bdf8',
    'NUCLEO': '#38bdf8',
    'OESTE':  '#a855f7',
    'LESTE':  '#34d399',
    'SUL':    '#f59e0b'
  };

  function getSectorColor(sectorName) {
    var key = (sectorName || '').trim().toUpperCase();
    return SECTOR_PALETTE[key] || '#94a3b8';
  }

  // ==========================================================================
  // DIVISÃO DOS SETORES GALÁCTICOS (VORONOI DISSOLVIDO)
  // ==========================================================================

  function clipPolygonByHalfPlane(edges, a, b, c, neighborIdx) {
    if (!edges.length) return [];

    function evalDist(p) {
      return a * p.x + b * p.y - c;
    }

    function intersect(p1, p2, d1, d2) {
      var t = d1 / (d1 - d2);
      return {
        x: p1.x + (p2.x - p1.x) * t,
        y: p1.y + (p2.y - p1.y) * t
      };
    }

    var result = [];
    var exitPoint = null;
    var entryPoint = null;

    for (var i = 0; i < edges.length; i++) {
      var edge = edges[i];
      var p1 = edge.p1;
      var p2 = edge.p2;
      var d1 = evalDist(p1);
      var d2 = evalDist(p2);
      var in1 = d1 <= 1e-6;
      var in2 = d2 <= 1e-6;

      if (in1 && in2) {
        result.push({ p1: p1, p2: p2, neighbor: edge.neighbor });
      } else if (in1 && !in2) {
        exitPoint = intersect(p1, p2, d1, d2);
        result.push({ p1: p1, p2: exitPoint, neighbor: edge.neighbor });
      } else if (!in1 && in2) {
        entryPoint = intersect(p1, p2, d1, d2);
        if (exitPoint) {
          result.push({ p1: exitPoint, p2: entryPoint, neighbor: neighborIdx });
          exitPoint = null;
        }
        result.push({ p1: entryPoint, p2: p2, neighbor: edge.neighbor });
      }
    }

    // Se o segmento que fecha a borda do meio-plano só se conectou ao dar a volta
    if (result.length > 0) {
      var last = result[result.length - 1];
      var first = result[0];
      var gap = Math.hypot(last.p2.x - first.p1.x, last.p2.y - first.p1.y);
      if (gap > 1e-3) {
        result.push({ p1: last.p2, p2: first.p1, neighbor: neighborIdx });
      }
    }

    return result;
  }

  function renderSectorDivisions(svg, sites, vbWidth, vbHeight) {
    var regionsGroup = svg.querySelector('.sector-regions');
    var boundariesGroup = svg.querySelector('.sector-boundaries');
    var labelsGroup = svg.querySelector('.sector-labels');
    if (!regionsGroup || !boundariesGroup || !labelsGroup) return;

    regionsGroup.innerHTML = '';
    boundariesGroup.innerHTML = '';
    labelsGroup.innerHTML = '';

    var validSites = sites.filter(function (s) {
      return s.sector && s.sector.length > 0;
    });
    if (validSites.length < 2) return;

    var baseRect = [
      { p1: { x: 0, y: 0 }, p2: { x: vbWidth, y: 0 }, neighbor: -1 },
      { p1: { x: vbWidth, y: 0 }, p2: { x: vbWidth, y: vbHeight }, neighbor: -1 },
      { p1: { x: vbWidth, y: vbHeight }, p2: { x: 0, y: vbHeight }, neighbor: -1 },
      { p1: { x: 0, y: vbHeight }, p2: { x: 0, y: 0 }, neighbor: -1 }
    ];

    var drawnEdges = {};
    var sectorSums = {};

    for (var i = 0; i < validSites.length; i++) {
      var si = validSites[i];
      var key = si.sector.toUpperCase();
      if (!sectorSums[key]) {
        sectorSums[key] = { label: key, sumX: 0, sumY: 0, count: 0 };
      }
      sectorSums[key].sumX += si.x;
      sectorSums[key].sumY += si.y;
      sectorSums[key].count += 1;

      var cellEdges = baseRect.slice();

      for (var j = 0; j < validSites.length; j++) {
        if (i === j) continue;
        var sj = validSites[j];
        var a = sj.x - si.x;
        var b = sj.y - si.y;
        var c = (sj.x * sj.x + sj.y * sj.y - si.x * si.x - si.y * si.y) / 2;
        cellEdges = clipPolygonByHalfPlane(cellEdges, a, b, c, j);
        if (!cellEdges.length) break;
      }

      if (!cellEdges.length) continue;

      var color = getSectorColor(si.sector);

      // Preenchimento translúcido da célula (sem costura entre vizinhos)
      var pointsStr = cellEdges.map(function (e) {
        return e.p1.x.toFixed(1) + ',' + e.p1.y.toFixed(1);
      }).join(' ');

      var poly = document.createElementNS(SVG_NS, 'polygon');
      poly.setAttribute('class', 'sector-region');
      poly.setAttribute('points', pointsStr);
      poly.setAttribute('fill', color);
      poly.setAttribute('stroke', color);
      regionsGroup.appendChild(poly);

      // Desenha apenas as arestas que separam planetas de setores diferentes
      for (var k = 0; k < cellEdges.length; k++) {
        var edge = cellEdges[k];
        if (edge.neighbor < 0) continue;

        var other = validSites[edge.neighbor];
        if (other.sector.toUpperCase() === key) continue;

        var edgeKey = i < edge.neighbor ? (i + '-' + edge.neighbor) : (edge.neighbor + '-' + i);
        if (drawnEdges[edgeKey]) continue;
        drawnEdges[edgeKey] = true;

        var line = document.createElementNS(SVG_NS, 'line');
        line.setAttribute('class', 'sector-boundary-line');
        line.setAttribute('x1', edge.p1.x.toFixed(1));
        line.setAttribute('y1', edge.p1.y.toFixed(1));
        line.setAttribute('x2', edge.p2.x.toFixed(1));
        line.setAttribute('y2', edge.p2.y.toFixed(1));
        boundariesGroup.appendChild(line);
      }
    }

    // Marca d'água dos nomes no centro visual de cada setor
    Object.keys(sectorSums).forEach(function (sectorKey) {
      var info = sectorSums[sectorKey];
      var cx = info.sumX / info.count;
      var cy = info.sumY / info.count;

      var text = document.createElementNS(SVG_NS, 'text');
      text.setAttribute('class', 'sector-label');
      text.setAttribute('x', cx.toFixed(1));
      text.setAttribute('y', cy.toFixed(1));
      text.textContent = info.label;
      labelsGroup.appendChild(text);
    });
  }

  // ==========================================================================
  // ALINHAMENTO DAS ROTAS GALÁCTICAS E ARCOS DE WORMHOLE AO CENTRO DOS PLANETAS
  // ==========================================================================

  function buildWormholeArcPath(a, b, mapCenterX, mapCenterY) {
    var dx = b.x - a.x;
    var dy = b.y - a.y;
    var dist = Math.hypot(dx, dy);
    if (dist < 1) {
      return 'M ' + a.x.toFixed(1) + ' ' + a.y.toFixed(1) + ' L ' + b.x.toFixed(1) + ' ' + b.y.toFixed(1);
    }

    var mx = (a.x + b.x) / 2;
    var my = (a.y + b.y) / 2;
    var nx = -dy / dist;
    var ny = dx / dist;

    // Direciona a curvatura para longe do centro da galáxia para não cruzar o núcleo
    var toEdgeX = mx - mapCenterX;
    var toEdgeY = my - mapCenterY;
    var sign = (nx * toEdgeX + ny * toEdgeY) >= 0 ? 1 : -1;

    var bend = Math.min(dist * 0.22, 165);
    var cx = mx + nx * bend * sign;
    var cy = my + ny * bend * sign;

    return 'M ' + a.x.toFixed(1) + ' ' + a.y.toFixed(1) +
           ' Q ' + cx.toFixed(1) + ' ' + cy.toFixed(1) +
           ' ' + b.x.toFixed(1) + ' ' + b.y.toFixed(1);
  }

  window.alignGalaxyRoutes = function () {
    var svg = document.getElementById('galaxy-grid');
    if (!svg) return;

    var svgRect = svg.getBoundingClientRect();
    if (!svgRect.width || !svgRect.height) return;

    var viewBox = svg.viewBox && svg.viewBox.baseVal;
    var vbWidth = viewBox && viewBox.width ? viewBox.width : svgRect.width;
    var vbHeight = viewBox && viewBox.height ? viewBox.height : svgRect.height;
    var scaleX = vbWidth / svgRect.width;
    var scaleY = vbHeight / svgRect.height;

    var centers = {};
    var sectorSites = [];

    document.querySelectorAll('.planets .planet-node').forEach(function (node) {
      var nameEl = node.querySelector('.planet-name');
      var orbEl = node.querySelector('.planet-orb-wrapper') || node.querySelector('.planet-img') || node;
      if (!nameEl || !orbEl) return;

      var orbRect = orbEl.getBoundingClientRect();
      if (!orbRect.width || !orbRect.height) return;

      var cx = ((orbRect.left + orbRect.width / 2) - svgRect.left) * scaleX;
      var cy = ((orbRect.top + orbRect.height / 2) - svgRect.top) * scaleY;

      centers[nameEl.textContent.trim().toUpperCase()] = { x: cx, y: cy };
      sectorSites.push({
        x: cx,
        y: cy,
        sector: (node.dataset.sector || '').trim()
      });
    });

    if (Object.keys(centers).length === 0) return;

    renderSectorDivisions(svg, sectorSites, vbWidth, vbHeight);

    svg.querySelectorAll('line[data-planet-a][data-planet-b]').forEach(function (line) {
      var a = centers[line.dataset.planetA];
      var b = centers[line.dataset.planetB];
      if (!a || !b) return;

      line.setAttribute('x1', a.x.toFixed(1));
      line.setAttribute('y1', a.y.toFixed(1));
      line.setAttribute('x2', b.x.toFixed(1));
      line.setAttribute('y2', b.y.toFixed(1));
    });

    var mapCenterX = vbWidth / 2;
    var mapCenterY = vbHeight / 2;
    svg.querySelectorAll('path[data-planet-a][data-planet-b]').forEach(function (pathEl) {
      var a = centers[pathEl.dataset.planetA];
      var b = centers[pathEl.dataset.planetB];
      if (!a || !b) return;

      pathEl.setAttribute('d', buildWormholeArcPath(a, b, mapCenterX, mapCenterY));
    });

    svg.querySelectorAll('circle[data-planet]').forEach(function (ring) {
      var c = centers[ring.dataset.planet];
      if (!c) return;

      ring.setAttribute('cx', c.x.toFixed(1));
      ring.setAttribute('cy', c.y.toFixed(1));
    });
  };

  // ==========================================================================
  // AGRUPAMENTO VISUAL DE FROTAS NO MAPA (groupable: false)
  // ==========================================================================

  function getExpandedFleetGroups() {
    try {
      return JSON.parse(sessionStorage.getItem(FLEET_GROUPS_STORAGE_KEY) || '[]');
    } catch (e) {
      return [];
    }
  }

  function saveExpandedFleetGroups(groups) {
    try {
      sessionStorage.setItem(FLEET_GROUPS_STORAGE_KEY, JSON.stringify(groups));
    } catch (e) {
      // Ignora falha de storage em modo restrito
    }
  }

  window.restoreExpandedFleetGroups = function () {
    var expanded = getExpandedFleetGroups();
    if (!expanded.length) return;

    expanded.forEach(function (groupId) {
      var container = document.getElementById(groupId);
      var toggle = document.querySelector('.fleet-group-toggle[data-group-id="' + groupId + '"]');
      if (container && toggle) {
        container.classList.add('is-expanded');
        toggle.classList.add('is-expanded');
      }
    });
  };

  window.toggleFleetGroup = function (groupId) {
    var container = document.getElementById(groupId);
    var toggle = document.querySelector('.fleet-group-toggle[data-group-id="' + groupId + '"]');
    if (!container || !toggle) return;

    var willExpand = !container.classList.contains('is-expanded');
    container.classList.toggle('is-expanded', willExpand);
    toggle.classList.toggle('is-expanded', willExpand);

    var expanded = getExpandedFleetGroups();
    var idx = expanded.indexOf(groupId);
    if (willExpand && idx === -1) {
      expanded.push(groupId);
    } else if (!willExpand && idx > -1) {
      expanded.splice(idx, 1);
    }
    saveExpandedFleetGroups(expanded);
  };

  // ==========================================================================
  // SINCRONIZAÇÃO EM SEGUNDO PLANO E MODAL TÁTICO (MAPA)
  // ==========================================================================

  window.syncMapBackground = function () {
    if (mapBackgroundSyncInFlight) {
      mapBackgroundSyncQueued = true;
      return Promise.resolve();
    }

    mapBackgroundSyncInFlight = true;

    return fetch(window.location.href, {
      credentials: 'same-origin',
      headers: {
        'X-Requested-With': 'XMLHttpRequest',
        'Accept': 'text/html'
      }
    })
      .then(function (response) {
        if (!response.ok) throw new Error('HTTP ' + response.status);
        return response.text();
      })
      .then(function (html) {
        var parser = new DOMParser();
        var doc = parser.parseFromString(html, 'text/html');

        var newControlPanel = doc.querySelector('.control_panel');
        var curControlPanel = document.querySelector('.control_panel');
        if (newControlPanel && curControlPanel) {
          curControlPanel.innerHTML = newControlPanel.innerHTML;
        }

        var newPlanets = doc.querySelector('.planets');
        var curPlanets = document.querySelector('.planets');
        if (newPlanets && curPlanets) {
          curPlanets.innerHTML = newPlanets.innerHTML;
          window.restoreExpandedFleetGroups();
        }

        var newSectors = doc.querySelector('.sectors');
        var curSectors = document.querySelector('.sectors');
        if (newSectors && curSectors) {
          curSectors.innerHTML = newSectors.innerHTML;
        }

        window.alignGalaxyRoutes();

        var globalTip = document.getElementById('global-tactical-tooltip');
        if (globalTip) globalTip.style.display = 'none';
      })
      .catch(function (err) {
        console.warn('[XWSG] Falha ao sincronizar mapa em segundo plano:', err);
      })
      .finally(function () {
        mapBackgroundSyncInFlight = false;
        if (mapBackgroundSyncQueued) {
          mapBackgroundSyncQueued = false;
          window.syncMapBackground();
        }
      });
  };

  window.resizeTacticalModalFrame = function () {
    var frame = document.getElementById('tactical-modal-frame');
    if (!frame || !frame.contentWindow) return;

    try {
      var doc = frame.contentDocument || frame.contentWindow.document;
      if (!doc || !doc.body) return;

      var contentHeight = Math.max(doc.body.scrollHeight, doc.body.offsetHeight);
      var maxHeight = Math.floor(window.innerHeight * 0.85);
      var finalHeight = Math.min(Math.max(contentHeight + 8, 180), maxHeight);
      frame.style.height = finalHeight + 'px';
    } catch (e) {
      frame.style.height = '75vh';
    }
  };

  window.resetTacticalModalPosition = function () {
    var modalWindow = document.getElementById('tactical-modal-window');
    if (!modalWindow) return;
    modalWindow.style.position = '';
    modalWindow.style.left = '';
    modalWindow.style.top = '';
    modalWindow.style.margin = '';
  };

  window.openTacticalModal = function (event, url, title, preferredWidth) {
    if (event) {
      event.preventDefault();
      event.stopPropagation();
    }

    var backdrop = document.getElementById('tactical-modal-backdrop');
    var modalWindow = document.getElementById('tactical-modal-window');
    var frame = document.getElementById('tactical-modal-frame');
    var titleEl = document.getElementById('tactical-modal-title');
    if (!backdrop || !frame || !modalWindow) return false;

    window.resetTacticalModalPosition();

    var targetWidth = Math.min(preferredWidth || 540, window.innerWidth - 32);
    modalWindow.style.width = targetWidth + 'px';

    titleEl.textContent = title || 'CARREGANDO TERMINAL...';
    frame.style.height = '240px';
    frame.src = url;
    backdrop.classList.add('is-open');

    frame.onload = function () {
      try {
        var win = frame.contentWindow;
        var doc = frame.contentDocument || win.document;

        win.refreshParent = function () {
          window.resizeTacticalModalFrame();
          window.syncMapBackground();
        };

        win.close = function () {
          window.parent.closeTacticalModalAndReload();
        };

        if (doc) {
          if (doc.title) titleEl.textContent = doc.title;

          var styleTag = doc.getElementById('modal-iframe-autoheight-style');
          if (!styleTag && doc.head) {
            styleTag = doc.createElement('style');
            styleTag.id = 'modal-iframe-autoheight-style';
            styleTag.textContent =
              'html, body { min-height: 0 !important; height: auto !important; margin: 0; overflow-x: hidden; }';
            doc.head.appendChild(styleTag);
          }

          doc.querySelectorAll('[onclick*="window.close"]').forEach(function (btn) {
            btn.setAttribute('onclick', 'window.parent.closeTacticalModalAndReload(); return false;');
          });

          window.resizeTacticalModalFrame();
          setTimeout(window.resizeTacticalModalFrame, 120);

          window.syncMapBackground();

          if (tacticalModalResizeObserver) tacticalModalResizeObserver.disconnect();
          if (window.ResizeObserver && doc.body) {
            tacticalModalResizeObserver = new ResizeObserver(function () {
              window.resizeTacticalModalFrame();
            });
            tacticalModalResizeObserver.observe(doc.body);
          }
        }
      } catch (e) {
        frame.style.height = '75vh';
      }
    };

    return false;
  };

  window.closeTacticalModalAndReload = function (event) {
    if (event && event.target && event.target.id !== 'tactical-modal-backdrop') return;

    var backdrop = document.getElementById('tactical-modal-backdrop');
    var frame = document.getElementById('tactical-modal-frame');

    if (tacticalModalResizeObserver) {
      tacticalModalResizeObserver.disconnect();
      tacticalModalResizeObserver = null;
    }

    if (frame) {
      frame.onload = null;
      frame.src = 'about:blank';
    }
    if (backdrop) backdrop.classList.remove('is-open');

    if (typeof window.hideGlobalLoader === 'function') {
      window.hideGlobalLoader();
    }

    window.syncMapBackground()
      .then(function () {
        if (typeof window.hideGlobalLoader === 'function') window.hideGlobalLoader();
      })
      .catch(function () {
        window.location.reload();
      });
  };

  window.refreshParent = function () {
    if (window.parent && window.parent !== window) {
      if (typeof window.parent.resizeTacticalModalFrame === 'function') {
        window.parent.resizeTacticalModalFrame();
      }
      if (typeof window.parent.syncMapBackground === 'function') {
        window.parent.syncMapBackground();
      }
    }
  };

  function initTacticalModalDrag() {
    var topbar = document.getElementById('tactical-modal-topbar');
    var modalWindow = document.getElementById('tactical-modal-window');
    if (!topbar || !modalWindow || topbar.dataset.dragBound === '1') return;
    topbar.dataset.dragBound = '1';

    var isDragging = false;
    var offsetX = 0;
    var offsetY = 0;

    topbar.addEventListener('mousedown', function (e) {
      if (e.button !== 0 || e.target.closest('.tactical-modal-close')) return;

      var rect = modalWindow.getBoundingClientRect();
      isDragging = true;
      offsetX = e.clientX - rect.left;
      offsetY = e.clientY - rect.top;

      modalWindow.style.position = 'fixed';
      modalWindow.style.left = rect.left + 'px';
      modalWindow.style.top = rect.top + 'px';
      modalWindow.style.margin = '0';
      modalWindow.classList.add('is-dragging');
      e.preventDefault();
    });

    document.addEventListener('mousemove', function (e) {
      if (!isDragging) return;

      var maxLeft = Math.max(0, window.innerWidth - modalWindow.offsetWidth);
      var maxTop = Math.max(0, window.innerHeight - modalWindow.offsetHeight);
      var nextLeft = Math.min(Math.max(0, e.clientX - offsetX), maxLeft);
      var nextTop = Math.min(Math.max(0, e.clientY - offsetY), maxTop);

      modalWindow.style.left = nextLeft + 'px';
      modalWindow.style.top = nextTop + 'px';
    });

    document.addEventListener('mouseup', function () {
      if (!isDragging) return;
      isDragging = false;
      modalWindow.classList.remove('is-dragging');
    });
  }

  // ==========================================================================
  // SELETOR CUSTOMIZADO DE CORES TÁTICAS (_color_picker)
  // ==========================================================================

  function closeAllColorDropdowns(exceptDropdown) {
    document.querySelectorAll('.tactical-color-dropdown.is-open').forEach(function (dd) {
      if (dd === exceptDropdown) return;
      dd.classList.remove('is-open');
      var trig = dd.querySelector('.tactical-color-trigger');
      if (trig) trig.setAttribute('aria-expanded', 'false');
    });
  }

  function initTacticalColorPickers() {
    document.querySelectorAll('.tactical-color-dropdown').forEach(function (dropdown) {
      if (dropdown.dataset.bound === '1') return;
      dropdown.dataset.bound = '1';

      var trigger = dropdown.querySelector('.tactical-color-trigger');
      var menu = dropdown.querySelector('.tactical-color-menu');
      var swatch = dropdown.querySelector('.color-swatch');
      var label = dropdown.querySelector('.color-label');
      var inputId = dropdown.dataset.inputId;
      var input = inputId ? document.getElementById(inputId) : dropdown.parentElement.querySelector('input[type="hidden"]');
      var targetId = dropdown.dataset.targetContainer;
      var targetEl = targetId ? document.getElementById(targetId) : null;

      if (!trigger || !menu) return;

      trigger.addEventListener('click', function (e) {
        e.stopPropagation();
        var willOpen = !dropdown.classList.contains('is-open');
        closeAllColorDropdowns(dropdown);
        dropdown.classList.toggle('is-open', willOpen);
        trigger.setAttribute('aria-expanded', willOpen ? 'true' : 'false');
      });

      menu.querySelectorAll('.tactical-color-option').forEach(function (opt) {
        opt.addEventListener('click', function (e) {
          e.stopPropagation();
          var val = opt.dataset.value;
          var txt = opt.dataset.label;
          var sw = opt.dataset.swatch;
          var color = opt.dataset.textcolor;

          if (input) input.value = val;
          if (label) {
            label.textContent = txt;
            label.style.color = color;
          }
          if (swatch) {
            swatch.style.background = sw;
            swatch.style.boxShadow = '0 0 8px ' + color;
          }
          trigger.style.borderColor = color;

          if (targetEl && val && val.charAt(0) === '#') {
            targetEl.style.setProperty('--squad-color', val);
          }

          menu.querySelectorAll('.tactical-color-option').forEach(function (el) {
            el.classList.remove('is-selected');
          });
          opt.classList.add('is-selected');
          dropdown.classList.remove('is-open');
          trigger.setAttribute('aria-expanded', 'false');
        });
      });
    });
  }

  // ==========================================================================
  // TERMINAL DE EDIÇÃO DE ESQUADRÃO (edit.html.erb)
  // ==========================================================================

  function initEditSquadTerminal() {
    var terminal = document.getElementById('squad_edit_terminal');
    if (terminal) {
      if (terminal.dataset.modalTitle) {
        document.title = terminal.dataset.modalTitle;
      }
      if (terminal.dataset.refreshParent === 'true' && typeof window.refreshParent === 'function') {
        window.refreshParent();
      }
    }

    var aiToggle = document.getElementById('squad_ai_toggle');
    var aiSelect = document.getElementById('squad_ai_level');
    var aiGroup = document.getElementById('squad_ai_level_group');

    if (!aiToggle || !aiSelect || !aiGroup) return;

    function syncAiState() {
      var active = aiToggle.checked;
      aiSelect.disabled = !active;
      aiGroup.classList.toggle('is-disabled', !active);
    }

    if (aiToggle.dataset.bound !== '1') {
      aiToggle.dataset.bound = '1';
      aiToggle.addEventListener('change', syncAiState);
    }
    syncAiState();
  }

  // ==========================================================================
  // LISTENERS GLOBAIS E INICIALIZAÇÃO
  // ==========================================================================

  if (!window.__xwsgSquadListenersBound) {
    window.__xwsgSquadListenersBound = true;

    document.addEventListener('click', function () {
      closeAllColorDropdowns(null);
    });

    document.addEventListener('keydown', function (e) {
      var backdrop = document.getElementById('tactical-modal-backdrop');
      if (e.key === 'Escape' && backdrop && backdrop.classList.contains('is-open')) {
        window.closeTacticalModalAndReload();
      }
    });

    window.addEventListener('resize', function () {
      var backdrop = document.getElementById('tactical-modal-backdrop');
      if (backdrop && backdrop.classList.contains('is-open')) {
        window.resizeTacticalModalFrame();
      }
      window.alignGalaxyRoutes();
    });

    window.addEventListener('load', function () {
      window.alignGalaxyRoutes();
    });
  }

  function initSquadViews() {
    initTacticalModalDrag();
    initTacticalColorPickers();
    initEditSquadTerminal();
    window.restoreExpandedFleetGroups();
    window.alignGalaxyRoutes();
  }

  document.addEventListener('DOMContentLoaded', initSquadViews);
  document.addEventListener('turbo:load', initSquadViews);
})();