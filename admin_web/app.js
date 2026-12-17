// Paw Rescue — Web Admin Panel
// Talks to the same Supabase project as the Flutter app (tables: profiles, animal_cases; bucket: case-photos).

const ANIMAL_TYPES = ['Dog', 'Cat', 'Bird', 'Wildlife', 'Other'];
const CATEGORIES = ['Injured stray', 'Abandoned pet', 'Trapped animal', 'Lost pet', 'Suspected cruelty', 'Wildlife in distress'];
const STATUSES = ['New', 'Rescue in progress', 'Rescued'];
const DEFAULT_POS = [2.14619, 102.42560]; // Merlimau, Melaka (same as the testing guide)

const db = supabase.createClient(PAW_CONFIG.SUPABASE_URL, PAW_CONFIG.SUPABASE_KEY);
const $ = (id) => document.getElementById(id);

let allReports = [];
let photoUrls = {};      // photo_path -> signed URL
let current = null;      // report open in the dialog
let addMap, addMarker, detailMap, detailMarker;

// ---------- helpers ----------
function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}
function fmtDate(iso) {
  return new Date(iso).toLocaleString('en-MY', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' });
}
function localDay(iso) { // yyyy-mm-dd in the browser's time zone, to compare with <input type="date">
  const d = new Date(iso);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}
function badge(status) { return `<span class="badge ${status.replaceAll(' ', '-')}">${esc(status)}</span>`; }
function userOf(r) { return r.profiles ? r.profiles.username : '(unknown)'; }
function fillSelect(el, values, keepFirst = false) {
  if (!keepFirst) el.innerHTML = '';
  values.forEach((v) => el.add(new Option(v, v)));
}
function toast(msg) {
  const t = $('toast'); t.textContent = msg; t.classList.add('show');
  clearTimeout(t._timer); t._timer = setTimeout(() => t.classList.remove('show'), 2600);
}
function randomName(ext) {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('') + '.' + ext;
}

// ---------- login / logout ----------
$('loginForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  $('loginError').textContent = '';
  $('loginBtn').disabled = true;
  const { error } = await db.auth.signInWithPassword({ email: $('loginEmail').value.trim(), password: $('loginPassword').value });
  $('loginBtn').disabled = false;
  if (error) { $('loginError').textContent = error.message; return; }
  await enterApp();
});

$('registerBtn').addEventListener('click', async () => {
  const email = $('loginEmail').value.trim(), password = $('loginPassword').value;
  const full_name = $('regName').value.trim(), username = $('regUsername').value.trim().toLowerCase();
  if (!email || password.length < 6 || !full_name || !/^[a-z0-9_]{3,30}$/.test(username)) {
    $('loginError').textContent = 'Fill in email, password (6+ characters), full name and a username (3-30 of a-z, 0-9, _).';
    return;
  }
  $('registerBtn').disabled = true;
  const { error } = await db.auth.signUp({ email, password, options: { data: { full_name, username } } });
  $('registerBtn').disabled = false;
  $('loginError').textContent = error ? error.message
    : 'Account created! (If Supabase asks, confirm your email.) Now make it an admin in Supabase, then log in.';
  if (!error) await db.auth.signOut();
});

$('logoutBtn').addEventListener('click', async () => {
  await db.auth.signOut();
  $('appView').hidden = true; $('loginView').hidden = false;
});

async function enterApp() {
  const { data: { user } } = await db.auth.getUser();
  if (!user) return;
  const { data: profile, error } = await db.from('profiles').select('full_name, username, is_admin').eq('id', user.id).single();
  if (error || !profile?.is_admin) {
    await db.auth.signOut();
    $('loginError').textContent = 'This account is not an admin. Ask your group to set is_admin = true for it.';
    return;
  }
  $('adminName').textContent = `Hi, ${profile.full_name}`;
  $('loginView').hidden = true; $('appView').hidden = false;
  showView('dashboard');
  await loadReports();
}

// ---------- navigation ----------
document.querySelectorAll('.tab').forEach((btn) => btn.addEventListener('click', () => showView(btn.dataset.view)));
function showView(name) {
  document.querySelectorAll('.view').forEach((v) => (v.hidden = v.id !== name));
  document.querySelectorAll('.tab').forEach((t) => t.classList.toggle('active', t.dataset.view === name));
  if (name === 'add') setupAddMap();
}

// ---------- READ: load reports ----------
async function loadReports() {
  const { data, error } = await db
    .from('animal_cases')
    .select('*, profiles(username, full_name)')
    .order('submitted_at', { ascending: false });
  if (error) { toast('Could not load reports: ' + error.message); return; }
  allReports = data;

  const paths = data.map((r) => r.photo_path).filter(Boolean);
  photoUrls = {};
  if (paths.length) {
    const { data: signed } = await db.storage.from('case-photos').createSignedUrls(paths, 3600);
    (signed || []).forEach((s) => { if (s.signedUrl) photoUrls[s.path] = s.signedUrl; });
  }
  renderDashboard();
  renderReports();
}

async function renderDashboard() {
  const { count } = await db.from('profiles').select('id', { count: 'exact', head: true });
  $('statUsers').textContent = count ?? '–';
  $('statReports').textContent = allReports.length;
  $('statOpen').textContent = allReports.filter((r) => r.status !== 'Rescued').length;
  $('statRescued').textContent = allReports.filter((r) => r.status === 'Rescued').length;
  $('recentBody').innerHTML = allReports.slice(0, 8).map((r) => `
    <tr><td>${esc(userOf(r))}</td><td>${esc(r.animal_type)}</td><td>${esc(r.category)}</td>
    <td>${fmtDate(r.submitted_at)}</td><td>${badge(r.status)}</td></tr>`).join('')
    || '<tr><td colspan="5" class="muted">No reports yet.</td></tr>';
}

// ---------- search & filter ----------
['fSearch', 'fAnimal', 'fCategory', 'fDate', 'fStatus'].forEach((id) => $(id).addEventListener('input', renderReports));
$('fClear').addEventListener('click', () => {
  ['fSearch', 'fAnimal', 'fCategory', 'fDate', 'fStatus'].forEach((id) => ($(id).value = ''));
  renderReports();
});
$('refreshBtn').addEventListener('click', loadReports);

function renderReports() {
  const q = $('fSearch').value.trim().toLowerCase();
  const animal = $('fAnimal').value, category = $('fCategory').value, date = $('fDate').value, status = $('fStatus').value;

  const rows = allReports.filter((r) =>
    (!animal || r.animal_type === animal) &&
    (!category || r.category === category) &&
    (!status || r.status === status) &&
    (!date || localDay(r.submitted_at) === date) &&
    (!q || [userOf(r), r.profiles?.full_name, r.description, r.animal_type, r.category].join(' ').toLowerCase().includes(q)));

  $('resultCount').textContent = `${rows.length} of ${allReports.length} reports`;
  $('reportsBody').innerHTML = rows.map((r) => {
    const url = photoUrls[r.photo_path];
    return `<tr>
      <td title="${esc(r.id)}">${esc(r.id.slice(0, 8))}</td>
      <td>${esc(userOf(r))}</td>
      <td>${fmtDate(r.submitted_at)}</td>
      <td class="agent">${esc(r.user_agent)}</td>
      <td>${esc(r.animal_type)}</td>
      <td>${esc(r.category)}</td>
      <td class="desc">${esc(r.description)}</td>
      <td>${url ? `<img class="thumb" src="${esc(url)}" alt="photo" data-open="${esc(r.id)}">` : '<span class="muted">—</span>'}</td>
      <td><a href="https://www.openstreetmap.org/?mlat=${r.latitude}&mlon=${r.longitude}#map=17/${r.latitude}/${r.longitude}" target="_blank">${r.latitude.toFixed(5)}, ${r.longitude.toFixed(5)}</a></td>
      <td>${badge(r.status)}</td>
      <td class="actions">
        <button class="btn ghost sm" data-open="${esc(r.id)}">View / Edit</button>
        <button class="btn danger sm" data-delete="${esc(r.id)}">Delete</button>
      </td></tr>`;
  }).join('') || '<tr><td colspan="11" class="muted">No reports match.</td></tr>';
}

$('reportsBody').addEventListener('click', (e) => {
  const openId = e.target.dataset.open, delId = e.target.dataset.delete;
  if (openId) openDetail(allReports.find((r) => r.id === openId));
  if (delId) deleteCase(allReports.find((r) => r.id === delId));
});

// ---------- READ (details) + UPDATE ----------
function openDetail(r) {
  current = r;
  $('dTitle').textContent = `Report #${r.id.slice(0, 8)}`;
  $('dUser').textContent = r.profiles ? `${r.profiles.full_name} (@${r.profiles.username})` : '(unknown)';
  $('dDate').textContent = fmtDate(r.submitted_at);
  $('dAgent').textContent = r.user_agent;
  $('dAnimal').value = r.animal_type;
  $('dCategory').value = r.category;
  $('dDesc').value = r.description;
  $('dLat').value = r.latitude;
  $('dLng').value = r.longitude;
  $('dStatus').value = r.status;
  const url = photoUrls[r.photo_path];
  $('dPhoto').innerHTML = url ? `<a href="${esc(url)}" target="_blank"><img src="${esc(url)}" alt="Uploaded photo"></a>` : 'No photo';
  $('detailDialog').showModal();

  const pos = [r.latitude, r.longitude];
  if (!detailMap) {
    detailMap = L.map('detailMap');
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { attribution: '© OpenStreetMap contributors' }).addTo(detailMap);
    detailMarker = L.marker(pos, { draggable: true }).addTo(detailMap);
    detailMarker.on('dragend', () => { const p = detailMarker.getLatLng(); $('dLat').value = p.lat.toFixed(6); $('dLng').value = p.lng.toFixed(6); });
  }
  detailMarker.setLatLng(pos);
  setTimeout(() => { detailMap.invalidateSize(); detailMap.setView(pos, 16); }, 50);
}

$('saveBtn').addEventListener('click', async () => {
  if (!$('editForm').reportValidity()) return;
  $('saveBtn').disabled = true;
  const { error } = await db.from('animal_cases').update({
    animal_type: $('dAnimal').value,
    category: $('dCategory').value,
    description: $('dDesc').value.trim(),
    latitude: Number($('dLat').value),
    longitude: Number($('dLng').value),
    status: $('dStatus').value,
  }).eq('id', current.id);
  $('saveBtn').disabled = false;
  if (error) { toast('Save failed: ' + error.message); return; }
  $('detailDialog').close();
  toast('Case updated — the mobile map will show the change.');
  loadReports();
});

// ---------- DELETE ----------
$('deleteBtn').addEventListener('click', async () => { if (await deleteCase(current)) $('detailDialog').close(); });

async function deleteCase(r) {
  if (!confirm(`Delete this ${r.animal_type} case (${r.category})? This cannot be undone.`)) return false;
  const { error } = await db.from('animal_cases').delete().eq('id', r.id);
  if (error) { toast('Delete failed: ' + error.message); return false; }
  if (r.photo_path) await db.storage.from('case-photos').remove([r.photo_path]);
  toast('Case deleted.');
  loadReports();
  return true;
}

// ---------- CREATE ----------
function setupAddMap() {
  if (addMap) { setTimeout(() => addMap.invalidateSize(), 50); return; }
  addMap = L.map('addMap').setView(DEFAULT_POS, 14);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { attribution: '© OpenStreetMap contributors' }).addTo(addMap);
  addMarker = L.marker(DEFAULT_POS).addTo(addMap);
  const setPos = (lat, lng) => { addMarker.setLatLng([lat, lng]); $('aLat').value = lat.toFixed(6); $('aLng').value = lng.toFixed(6); };
  setPos(...DEFAULT_POS);
  addMap.on('click', (e) => setPos(e.latlng.lat, e.latlng.lng));
  setTimeout(() => addMap.invalidateSize(), 50);
}

$('addForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  $('addBtn').disabled = true;
  let photoPath = null;
  try {
    const { data: { user } } = await db.auth.getUser();
    const file = $('aPhoto').files[0];
    if (file) {
      const ext = (file.type.split('/')[1] || 'jpg').replace('jpeg', 'jpg');
      photoPath = `${user.id}/${randomName(ext)}`; // bucket rule: first folder must be the uploader's id
      const { error: upErr } = await db.storage.from('case-photos').upload(photoPath, file, { contentType: file.type });
      if (upErr) throw upErr;
    }
    const { error } = await db.from('animal_cases').insert({
      animal_type: $('aAnimal').value,
      category: $('aCategory').value,
      status: $('aStatus').value,
      description: $('aDesc').value.trim(),
      latitude: Number($('aLat').value),
      longitude: Number($('aLng').value),
      photo_path: photoPath,
      user_agent: ('Paw Rescue Admin Web · ' + navigator.userAgent).slice(0, 300),
    });
    if (error) throw error;
    toast('New case added.');
    $('addForm').reset(); setupAddMap(); addMarker.setLatLng(DEFAULT_POS);
    $('aLat').value = DEFAULT_POS[0]; $('aLng').value = DEFAULT_POS[1];
    await loadReports();
    showView('reports');
  } catch (err) {
    if (photoPath) await db.storage.from('case-photos').remove([photoPath]);
    toast('Could not add case: ' + err.message);
  } finally {
    $('addBtn').disabled = false;
  }
});

// ---------- start ----------
fillSelect($('fAnimal'), ANIMAL_TYPES, true);
fillSelect($('fCategory'), CATEGORIES, true);
fillSelect($('fStatus'), STATUSES, true);
[['aAnimal', ANIMAL_TYPES], ['aCategory', CATEGORIES], ['aStatus', STATUSES],
 ['dAnimal', ANIMAL_TYPES], ['dCategory', CATEGORIES], ['dStatus', STATUSES]].forEach(([id, v]) => fillSelect($(id), v));

db.auth.getSession().then(({ data: { session } }) => { if (session) enterApp(); });

// ---------- SHELTER MANAGEMENT ----------

let allShelters = [];
let editingShelterId = null;

// Load shelters from Supabase
async function loadShelters() {
  $('sCount').textContent = 'Loading shelters...';

  const { data, error } = await db
    .from('shelters')
    .select('*')
    .order('name', { ascending: true });

  if (error) {
    allShelters = [];
    renderShelters();
    $('sCount').textContent =
      'Unable to load shelters: ' + error.message;
    return;
  }

  allShelters = data || [];
  renderShelters();
}

// Display and search shelter records
function renderShelters() {
  const search = $('sSearch').value.trim().toLowerCase();

  const filtered = allShelters.filter(s =>
    [s.name, s.address, s.phone, s.email, s.status]
      .some(value =>
        String(value || '').toLowerCase().includes(search)
      )
  );

  $('sCount').textContent =
    `${filtered.length} of ${allShelters.length} shelters`;

  $('sheltersBody').innerHTML = filtered.length
    ? filtered.map(s => `
      <tr>
        <td>${esc(s.name)}</td>
        <td>${esc(s.phone || '-')}</td>
        <td>${esc(s.email || '-')}</td>
        <td>${esc(s.address)}</td>
        <td><span class="badge">${esc(s.status)}</span></td>
        <td>
          <button class="btn ghost"
            data-shelter-edit="${esc(s.id)}">
            View / Edit
          </button>
          <button class="btn danger"
            data-shelter-delete="${esc(s.id)}">
            Delete
          </button>
        </td>
      </tr>
    `).join('')
    : '<tr><td colspan="6">No shelters found.</td></tr>';
}

// Open Add or Edit form
function openShelterForm(shelter = null) {
  $('shelterForm').reset();

  editingShelterId = shelter ? shelter.id : null;

  $('sFormTitle').textContent =
    shelter ? 'Edit Shelter' : 'Add Shelter';

  if (shelter) {
    $('sName').value = shelter.name || '';
    $('sPhone').value = shelter.phone || '';
    $('sEmail').value = shelter.email || '';
    $('sAddress').value = shelter.address || '';
    $('sStatus').value = shelter.status || 'Active';
    $('sNotes').value = shelter.notes || '';
  }

  $('shelterForm').hidden = false;
  $('shelterForm').scrollIntoView({ behavior: 'smooth' });
}

// Close form
function closeShelterForm() {
  $('shelterForm').hidden = true;
  $('shelterForm').reset();
  editingShelterId = null;
}

// Add or update shelter
$('shelterForm').addEventListener('submit', async (e) => {
  e.preventDefault();

  const shelter = {
    name: $('sName').value.trim(),
    phone: $('sPhone').value.trim(),
    email: $('sEmail').value.trim(),
    address: $('sAddress').value.trim(),
    status: $('sStatus').value,
    notes: $('sNotes').value.trim()
  };

  if (!shelter.name || !shelter.address) {
    toast('Please enter shelter name and address.');
    return;
  }

  const saveButton = e.currentTarget.querySelector(
    'button[type="submit"]'
  );

  saveButton.disabled = true;

  try {
    let result;

    if (editingShelterId) {
      result = await db
        .from('shelters')
        .update(shelter)
        .eq('id', editingShelterId);
    } else {
      result = await db
        .from('shelters')
        .insert(shelter);
    }

    if (result.error) throw result.error;

    toast(editingShelterId
      ? 'Shelter updated successfully.'
      : 'Shelter added successfully.');

    closeShelterForm();
    await loadShelters();

  } catch (error) {
    toast('Could not save shelter: ' + error.message);
  } finally {
    saveButton.disabled = false;
  }
});

// Delete shelter
async function deleteShelter(id) {
  const shelter = allShelters.find(s => s.id === id);

  if (!shelter) return;

  if (!confirm(`Delete "${shelter.name}"?`)) return;

  const { error } = await db
    .from('shelters')
    .delete()
    .eq('id', id);

  if (error) {
    toast('Could not delete shelter: ' + error.message);
    return;
  }

  closeShelterForm();
  toast('Shelter deleted successfully.');
  await loadShelters();
}

// Shelter button events
$('sAdd').addEventListener('click', () => {
  openShelterForm();
});

$('sCancel').addEventListener('click', closeShelterForm);

$('sRefresh').addEventListener('click', loadShelters);

$('sSearch').addEventListener('input', renderShelters);

$('sheltersBody').addEventListener('click', (e) => {
  const edit = e.target.closest('[data-shelter-edit]');
  const del = e.target.closest('[data-shelter-delete]');

  if (edit) {
    const shelter = allShelters.find(
      s => s.id === edit.dataset.shelterEdit
    );

    if (shelter) openShelterForm(shelter);
  }

  if (del) {
    deleteShelter(del.dataset.shelterDelete);
  }
});

// Load shelters when opening the tab
document.querySelector('[data-view="shelters"]')
  .addEventListener('click', () => {
    closeShelterForm();
    loadShelters();
  });
