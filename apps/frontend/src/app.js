const rows = document.getElementById('rows');
const info = document.getElementById('info');
const errorBox = document.getElementById('error');
const form = document.getElementById('form');

async function load() {
  try {
    const res = await fetch('/api/products');
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    info.textContent = `API ${data.version} · respondido por el pod ${data.pod}`;
    rows.replaceChildren(...data.products.map((p) => {
      const tr = document.createElement('tr');
      for (const value of [p.id, p.name, `S/ ${p.price.toFixed(2)}`]) {
        const td = document.createElement('td');
        td.textContent = value; // textContent evita inyeccion de HTML
        tr.appendChild(td);
      }
      return tr;
    }));
    errorBox.textContent = '';
  } catch (err) {
    errorBox.textContent = `No se pudo cargar el catálogo (${err.message})`;
  }
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  const body = Object.fromEntries(new FormData(form));
  try {
    const res = await fetch('/api/products', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: body.name, price: Number(body.price) }),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    form.reset();
    await load();
  } catch (err) {
    errorBox.textContent = `No se pudo guardar (${err.message})`;
  }
});

load();
