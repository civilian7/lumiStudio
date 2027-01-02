const query = document.querySelector("#query");
const results = document.querySelector("#results");
const units = document.querySelector("#units");
function search() {
  const text = query.value.trim().toLowerCase();
  results.replaceChildren();
  for (const link of units.children) {
    link.hidden = !link.textContent.toLowerCase().includes(text);
  }
  if (!text) return;
  const hits = symbols.filter(([name]) => name.toLowerCase().includes(text));
  const exact = name => name.toLowerCase().endsWith("." + text);
  hits.sort(([a], [b]) => Number(exact(b)) - Number(exact(a)));
  for (const [name, href] of hits.slice(0, 100)) {
    const link = document.createElement("a");
    link.href = href;
    link.textContent = name;
    results.append(link);
  }
  if (hits.length > 100) results.append("100개까지만 표시합니다. 검색어를 더 입력하세요.");
}
query.addEventListener("input", search);
search();
