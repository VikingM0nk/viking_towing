window.addEventListener('message', function(event) {
    let data = event.data;

    if (data.type === "toggleTablet") {
        const tablet = document.getElementById("viking-tablet");
        if (tablet) {
            if (data.status) tablet.classList.add("open");
            else tablet.classList.remove("open");
        }
        if (!data.status) {
            const sess = document.getElementById("impound-session");
            if (sess) sess.style.display = "none";
        }
        return;
    }

    if (data.type === "impoundSession") {
        switchTab("impound");
        const panel = document.getElementById("impound-session");
        if (panel) {
            panel.style.display = "block";
            const lot = document.getElementById("impound-lot-line");
            const pl = document.getElementById("impound-plate-line");
            if (lot) lot.textContent = "LOT: " + String(data.lotKey || "").toUpperCase();
            if (pl) pl.textContent = "PLATE: " + String(data.plate || "").toUpperCase();
            const notes = document.getElementById("impound-notes");
            if (notes) notes.value = "";
        }
        renderPhotoRoll(data.photos || []);
        return;
    }

    if (data.type === "photoRoll") {
        renderPhotoRoll(data.photos || []);
        return;
    }

    if (data.type === "updateTabletData") {
        window._callMgmt = data.callManagement || {};
        window._myServerId = data.myServerId;

        const callList = document.getElementById('call-list');
        if (callList && data.calls) {
            callList.innerHTML = '';

            const cm = window._callMgmt;
            const myId = window._myServerId;
            const allowDecline = cm.allowDecline !== false;
            const allowRelease = cm.allowRelease !== false;

            const calls = Object.values(data.calls);
            if (calls.length === 0) {
                callList.innerHTML = '<div class="empty-msg">No active callouts.</div>';
            } else {
            calls.forEach(call => {
                const isAssigned = call.status === 'assigned';
                const isMine = isAssigned && call.assignedTo === myId;
                const isOther = isAssigned && !isMine;
                const statusClass = isAssigned ? 'status-busy' : 'status-ready';
                const typeTag = call.type === 'tow_call' ? 'TOW' : (call.type === 'npc_accident' ? 'ACCIDENT' : 'CALL');

                let actions = `<button class="btn-tactical" onclick="setGPS(${call.coords.x}, ${call.coords.y})">LOCATE</button>`;

                if (!isAssigned && allowDecline) {
                    actions += `<button class="btn-decline" onclick="declineCall('${escapeJsString(call.id)}')">DECLINE</button>`;
                    actions += `<button class="btn-accept" onclick="acceptCall('${escapeJsString(call.id)}')">ACCEPT</button>`;
                } else if (!isAssigned) {
                    actions += `<button class="btn-accept" onclick="acceptCall('${escapeJsString(call.id)}')">ACCEPT</button>`;
                } else if (isMine) {
                    if (allowRelease) {
                        actions += `<button class="btn-tactical" onclick="releaseCall('${escapeJsString(call.id)}')">RELEASE</button>`;
                    }
                    if (allowDecline) {
                        actions += `<button class="btn-decline" onclick="declineCall('${escapeJsString(call.id)}')">CLEAR</button>`;
                    }
                    if (!allowRelease && !allowDecline) {
                        actions += `<span class="assigned-tag">IN PROGRESS</span>`;
                    }
                } else {
                    actions += `<span class="assigned-tag">OTHER UNIT</span>`;
                }

                callList.innerHTML += `
                    <div class="list-item ${statusClass}">
                        <div class="info">
                            <span class="call-id">[ ${escapeHtml(call.id)} ]</span>
                            <p>${escapeHtml(call.description)}</p>
                            <small>${escapeHtml(typeTag)} · ${escapeHtml(String(call.street || "").toUpperCase())}${call.sourceType ? " · " + escapeHtml(String(call.sourceType)) : ""}</small>
                        </div>
                        <div class="actions call-actions">${actions}</div>
                    </div>
                `;
            });
            }
        }

        const bountyList = document.getElementById('bounty-list');
        if (bountyList && data.bounties) {
            bountyList.innerHTML = '';

            Object.values(data.bounties).forEach(repo => {
                const hasLastSeen = repo.last_seen && typeof repo.last_seen.x === "number" && typeof repo.last_seen.y === "number";
                bountyList.innerHTML += `
                    <div class="list-item bounty">
                        <div class="info">
                            <span class="plate">${escapeHtml(repo.plate)}</span>
                            <p>MODEL: ${escapeHtml(String(repo.model))} | OWNER: ${escapeHtml(String(repo.owner))}</p>
                        </div>
                        <div class="actions">
                            <div class="payout">$${escapeHtml(String(repo.payout))}</div>
                            ${hasLastSeen ? `<button class="btn-tactical" onclick="setGPS(${repo.last_seen.x}, ${repo.last_seen.y})">TRACK</button>` : `<span class="assigned-tag">NO SIGNAL</span>`}
                        </div>
                    </div>
                `;
            });
        }

        const navDoc = document.getElementById("nav-documents");
        if (navDoc) {
            navDoc.style.display = data.documentsEnabled === false ? "none" : "";
        }

        const docInt = document.getElementById("doc-integration");
        if (docInt && data.integrations) {
            const inv = escapeHtml(data.integrations.inventory || "?");
            const bill = escapeHtml(data.integrations.billing || "?");
            const deal = escapeHtml(data.integrations.dealership || "?");
            docInt.innerHTML =
                `<strong>Inventory stack:</strong> ${inv}<br/>` +
                `<strong>Billing stack:</strong> ${bill}<br/>` +
                `<strong>${deal}</strong>`;
        }

        const billInput = document.getElementById("doc-bill");
        if (billInput && typeof data.defaultPrintFee === "number") {
            billInput.value = String(data.defaultPrintFee);
        }

        const lotList = document.getElementById('impound-list');
        if (lotList && data.impoundLot) {
            lotList.innerHTML = '';
            const rows = Array.isArray(data.impoundLot) ? data.impoundLot : [];
            rows.forEach(row => {
                const st = String(row.status || '').toUpperCase();
                const created = row.created_at ? String(row.created_at) : '';
                lotList.innerHTML += `
                    <div class="list-item lot-row">
                        <div class="info">
                            <span class="plate">${escapeHtml(row.plate)}</span>
                            <p>${escapeHtml(String(row.category || ''))} · ${escapeHtml(String(row.reason || ''))}</p>
                            <small>${escapeHtml(String(row.lot_key || ''))} · $${escapeHtml(String(row.fee_amount))} · ${escapeHtml(st)} · ${escapeHtml(created)}</small>
                        </div>
                        <div class="actions">
                            <span class="assigned-tag">${st === 'IN_LOT' ? 'IN LOT' : 'RELEASED'}</span>
                        </div>
                    </div>
                `;
            });
        }
    }
});

function escapeHtml(s) {
    return String(s)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

function escapeJsString(s) {
    return String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'");
}

function switchTab(targetId) {
    document.querySelectorAll(".nav-btn").forEach(b => b.classList.remove("active"));
    const btn = document.querySelector(`.nav-btn[data-target="${targetId}"]`);
    if (btn) btn.classList.add("active");

    document.querySelectorAll(".tab-content").forEach(s => s.classList.remove("active"));
    const section = document.getElementById(targetId);
    if (section) section.classList.add("active");
}

function renderPhotoRoll(photos) {
    const strip = document.getElementById("photo-strip");
    const impStrip = document.getElementById("impound-photo-strip");
    const html = (photos || []).map((url, i) => {
        const safe = escapeHtml(url);
        return `
          <a class="thumb" href="${safe}" target="_blank" rel="noopener" aria-label="Open image ${i + 1}">
            <img src="${safe}" alt="IMG ${i + 1}" />
            <span>IMG ${i + 1}</span>
          </a>
        `;
    }).join(" ");
    const empty = `<span class="assigned-tag">NO PHOTOS YET</span>`;
    if (strip) strip.innerHTML = html || empty;
    if (impStrip) impStrip.innerHTML = html || empty;
}

function closeTablet() {
    fetch(`https://${GetParentResourceName()}/closeTablet`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({})
    });
}

document.addEventListener("click", (e) => {
    const btn = e.target && e.target.closest ? e.target.closest(".nav-btn") : null;
    if (!btn) return;

    const target = btn.getAttribute("data-target");
    if (!target) return;

    switchTab(target);
});

document.addEventListener("DOMContentLoaded", () => {
    const btn = document.getElementById("close-tablet");
    if (btn) btn.addEventListener("click", closeTablet);

    const cap = document.getElementById("btn-capture");
    if (cap) cap.addEventListener("click", () => postNui("captureTabletPhoto", {}));

    const clr = document.getElementById("btn-photos-clear");
    if (clr) clr.addEventListener("click", () => postNui("clearPhotoRoll", {}));

    const ic = document.getElementById("btn-impound-capture");
    if (ic) ic.addEventListener("click", () => postNui("captureTabletPhoto", {}));

    const icl = document.getElementById("btn-impound-clear");
    if (icl) icl.addEventListener("click", () => postNui("clearPhotoRoll", {}));

    const sub = document.getElementById("btn-impound-submit");
    if (sub) sub.addEventListener("click", () => {
        const notes = document.getElementById("impound-notes");
        const val = notes ? notes.value : "";
        postNui("submitImpoundJob", { notes: val });
    });

    const docPrint = document.getElementById("btn-doc-print");
    if (docPrint) docPrint.addEventListener("click", () => {
        const plateEl = document.getElementById("doc-plate");
        const titleEl = document.getElementById("doc-title");
        const bodyEl = document.getElementById("doc-body");
        const billEl = document.getElementById("doc-bill");
        const typeEl = document.getElementById("doc-type");
        const billOwnEl = document.getElementById("doc-bill-owner");
        postNui("submitDocument", {
            reportType: typeEl ? typeEl.value : "impound",
            plate: plateEl ? plateEl.value : "",
            title: titleEl ? titleEl.value : "",
            body: bodyEl ? bodyEl.value : "",
            billAmount: billEl ? parseInt(billEl.value, 10) || 0 : 0,
            billOwner: billOwnEl ? billOwnEl.checked : false,
        });
    });
});

function postNui(name, body) {
    fetch(`https://${GetParentResourceName()}/${name}`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify(body || {})
    });
}

document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
        closeTablet();
    }
});

setInterval(() => {
    const el = document.getElementById("tablet-clock");
    if (!el) return;
    const d = new Date();
    const hh = String(d.getHours()).padStart(2, "0");
    const mm = String(d.getMinutes()).padStart(2, "0");
    el.textContent = `${hh}:${mm}`;
}, 1000);

function acceptCall(id) {
    fetch(`https://${GetParentResourceName()}/acceptCall`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({ id: id })
    });
}

function declineCall(id) {
    let reason = "";
    if (window._callMgmt && window._callMgmt.requireReason) {
        reason = prompt("Reason for declining / clearing this callout:") || "";
        if (!reason.trim()) return;
    }
    postNui("declineCall", { id: id, reason: reason });
}

function releaseCall(id) {
    postNui("releaseCall", { id: id });
}

function setGPS(x, y) {
    fetch(`https://${GetParentResourceName()}/setGPS`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({ coords: { x: x, y: y } })
    });
}
