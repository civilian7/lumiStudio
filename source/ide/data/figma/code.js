// Makes Figma layers of a lumi form exported by the form designer (.lumifigma.json): one frame a control, named as
// the component, with editable texts. Each frame keeps what it was made with, so that Export changes writes only what
// was changed since (.lumifigma-changes.json, which lumi form apply and the designer read).
figma.showUI(__html__, { width: 320, height: 200 });

const gray = (v) => ({ type: 'SOLID', color: { r: v, g: v, b: v } });
const ACCENT = { type: 'SOLID', color: { r: 0.1, g: 0.42, b: 0.78 } };
const WHITE = gray(1), TEXT = gray(0.13), MUTED = gray(0.55), LINE = gray(0.78), FACE = gray(0.96);

const fonts = new Map();

// Windows names a Korean font in Korean, Figma lists it by its English name
const FAMILIES = { '맑은 고딕': 'Malgun Gothic', '굴림': 'Gulim', '돋움': 'Dotum', '바탕': 'Batang', '궁서': 'Gungsuh' };

// the control's own font where this Figma has it, else Inter
async function fontOf(node) {
  const name = (node.font && node.font.name) || 'Segoe UI';
  const family = FAMILIES[name] || name;
  const style = node.font && node.font.bold ? 'Bold' : 'Regular';
  const key = family + '/' + style;
  if (!fonts.has(key)) {
    try {
      await figma.loadFontAsync({ family, style });
      fonts.set(key, { family, style });
    } catch (error) {
      await figma.loadFontAsync({ family: 'Inter', style });
      fonts.set(key, { family: 'Inter', style });
    }
  }
  return fonts.get(key);
}

function box(parent, name, x, y, width, height, fill, stroke, radius) {
  const frame = figma.createFrame();
  frame.name = name;
  parent.appendChild(frame);
  frame.x = x;
  frame.y = y;
  frame.resize(Math.max(width, 1), Math.max(height, 1));
  frame.fills = fill ? [fill] : [];
  frame.strokes = stroke ? [stroke] : [];
  frame.cornerRadius = radius || 0;
  return frame;
}

// a text in a box of the given width, centred on its height
async function text(parent, node, value, x, y, width, height, color, align) {
  if (!value) return;
  const font = await fontOf(node);
  const layer = figma.createText();
  layer.fontName = font;
  layer.fontSize = (node.font && node.font.size) || 12;
  layer.characters = value;
  layer.fills = [color || TEXT];
  parent.appendChild(layer);
  layer.textAutoResize = 'HEIGHT';
  layer.resize(Math.max(width, 1), layer.height);
  layer.textAlignHorizontal = align || 'LEFT';
  layer.x = x;
  layer.y = y + Math.max(0, (height - layer.height) / 2);
}

const ALIGN = { taLeftJustify: 'LEFT', taCenter: 'CENTER', taRightJustify: 'RIGHT' };

// the direct text of a control's frame; a navigator's and a list's texts are not properties
const textOf = (frame) => {
  const layer = frame.children.find((child) => child.type === 'TEXT');
  return layer ? layer.characters : '';
};
const round = (v) => Math.round(v);
const columnsOf = (frame) => {
  const head = frame.children.find((child) => child.name === 'header');
  return head ? head.children.map((cell) => ({ title: textOf(cell), width: round(cell.width) })) : [];
};

// what a frame is now, in the shape it is kept in
function state(frame, kind) {
  return {
    bounds: [round(frame.x), round(frame.y), round(frame.width), round(frame.height)],
    visible: frame.visible,
    text: kind === 'navigator' || kind === 'list' || kind === 'image' || kind === 'box' ? '' : textOf(frame),
    columns: kind === 'grid' ? columnsOf(frame) : []
  };
}

async function draw(parent, node) {
  const w = node.width, h = node.height, kind = node.kind;
  const look = {
    button: [FACE, LINE, 4], input: [WHITE, LINE, 4], combo: [WHITE, LINE, 4], memo: [WHITE, LINE, 4],
    list: [WHITE, LINE, 0], grid: [WHITE, LINE, 0], panel: [null, null, 0], group: [null, LINE, 4],
    navigator: [FACE, null, 0], splitter: [LINE, null, 0], image: [FACE, LINE, 0], pages: [null, LINE, 0],
    page: [null, null, 0], label: [null, null, 0], check: [null, null, 0], radio: [null, null, 0],
    box: [FACE, LINE, 0], scroll: [null, null, 0]
  }[kind] || [null, LINE, 0];
  const frame = box(parent, node.name + ' : ' + node.class, node.x, node.y, w, h, look[0], look[1], look[2]);
  frame.clipsContent = true;
  frame.visible = node.visible !== false;
  frame.opacity = node.enabled === false ? 0.5 : 1;

  if (kind === 'label') {
    await text(frame, node, node.text, 0, 0, w, h, TEXT, ALIGN[node.align]);
  } else if (kind === 'button') {
    await text(frame, node, node.text, 0, 0, w, h, TEXT, 'CENTER');
  } else if (kind === 'input' || kind === 'combo' || kind === 'memo') {
    const value = node.text && node.text !== node.name ? node.text : '';
    await text(frame, node, value || node.placeholder, 8, 0, w - 24, kind === 'memo' ? 28 : h,
      value ? TEXT : MUTED, ALIGN[node.align]);
    if (kind === 'combo') await text(frame, node, '\u25BE', w - 20, 0, 16, h, MUTED, 'CENTER');
  } else if (kind === 'check' || kind === 'radio') {
    const size = 16;
    const mark = box(frame, 'mark', 0, Math.max(0, (h - size) / 2), size, size, node.checked ? ACCENT : WHITE,
      LINE, kind === 'radio' ? size / 2 : 3);
    if (node.checked) await text(mark, node, '\u2713', 0, 0, size, size, WHITE, 'CENTER');
    await text(frame, node, node.text, size + 8, 0, w - size - 8, h, TEXT);
  } else if (kind === 'group') {
    await text(frame, node, node.text, 8, 2, w - 16, 18, MUTED);
  } else if (kind === 'list') {
    const items = node.items || [];
    for (let i = 0; i < items.length && i * 22 < h; i++)
      await text(frame, node, items[i], 8, i * 22, w - 16, 22, TEXT);
  } else if (kind === 'grid') {
    const head = box(frame, 'header', 0, 0, w, 24, FACE, LINE, 0);
    let x = 0;
    for (const column of node.columns || []) {
      const cell = box(head, column.title, x, 0, column.width, 24, null, LINE, 0);
      await text(cell, node, column.title, 6, 0, column.width - 12, 24, TEXT);
      x += column.width;
    }
    for (let y = 48; y < h; y += 24) box(frame, 'row line', 0, y, w, 1, FACE, null, 0);
  } else if (kind === 'navigator') {
    const marks = ['\u23EE', '\u25C0', '\u25B6', '\u23ED', '+', '\u2212', '\u270E', '\u2713', '\u2715', '\u21BB'];
    for (let i = 0; i < marks.length; i++)
      await text(frame, node, marks[i], i * w / marks.length, 0, w / marks.length, h, MUTED, 'CENTER');
  } else if ((kind === 'image' || kind === 'box') && !(node.children || []).length) {
    await text(frame, node, node.class, 0, 0, w, h, MUTED, 'CENTER');
  } else if (kind === 'page' && node.text) {
    frame.name = node.text + ' (' + frame.name + ')';
  }

  // before the children: a child frame's own texts are not this one's
  const kept = state(frame, kind);
  kept.name = node.name;
  kept.kind = kind;
  kept.placeholder = (kind === 'input' || kind === 'combo' || kind === 'memo') && (!node.text || node.text === node.name);
  frame.setPluginData('lumi', JSON.stringify(kept));

  for (const child of node.children || []) await draw(frame, child);
}

const dataOf = (layer) => {
  const text = layer.getPluginData('lumi');
  return text ? JSON.parse(text) : null;
};

// the form frame a selected layer is in (itself too)
function formOf(layer) {
  for (let at = layer; at && at.type !== 'PAGE'; at = at.parent)
    if (at.getPluginData('lumiForm')) return at;
  return null;
}

// what differs from what the frames were made with
function changesOf(frame) {
  const form = JSON.parse(frame.getPluginData('lumiForm'));
  const result = { lumiFigmaChanges: 1, form: form.name, changes: [], removed: [], added: [] };
  const client = frame.children.find((child) => child.name === 'client');
  const bar = frame.children.find((child) => child.name === 'title bar');

  const root = { name: form.name, kind: 'form' };
  const size = [0, 0, round(frame.width), round(frame.height) - 32];
  if (size[2] !== form.width || size[3] !== form.height) {
    root.bounds = size;
    root.was = [0, 0, form.width, form.height];
  }
  if (bar && textOf(bar) !== form.title) root.text = textOf(bar);
  if (root.bounds || root.text !== undefined) result.changes.push(root);

  const seen = new Set();
  const walk = (layer, parent) => {
    for (const child of layer.children || []) {
      const was = child.type === 'FRAME' ? dataOf(child) : null;
      if (!was || seen.has(was.name)) {
        // the parts the plugin drew (marks, headers, texts) are not new layers
        const part = layer !== client && (child.type === 'TEXT' || ['mark', 'header', 'row line'].includes(child.name));
        if (!part) result.added.push(child.name);
        continue;
      }
      seen.add(was.name);
      const now = state(child, was.kind);
      const change = { name: was.name, kind: was.kind };
      if (now.bounds.some((v, i) => v !== was.bounds[i])) {
        change.bounds = now.bounds;
        change.was = was.bounds;
      }
      if (now.visible !== was.visible) change.visible = now.visible;
      if (now.text !== was.text) change[was.placeholder ? 'placeholder' : 'text'] = now.text;
      const columns = [];
      now.columns.forEach((column, i) => {
        const old = was.columns[i];
        if (!old) return;
        const one = { index: i };
        if (column.width !== old.width) one.width = column.width;
        if (column.title !== old.title) one.title = column.title;
        if (Object.keys(one).length > 1) columns.push(one);
      });
      if (columns.length) change.columns = columns;
      if (parent !== (form.parents[was.name] || '')) {
        change.parent = parent;
        delete change.bounds;
      }
      if (Object.keys(change).length > 2) result.changes.push(change);
      walk(child, was.name);
    }
  };
  if (client) walk(client, '');
  result.removed = Object.keys(form.parents).filter((name) => !seen.has(name));
  return result;
}

function exportChanges() {
  const picked = figma.currentPage.selection.map(formOf).filter(Boolean);
  const frames = picked.length ? picked : figma.currentPage.children.filter((child) => child.getPluginData('lumiForm'));
  const done = new Set();
  let count = 0;
  for (const frame of frames) {
    if (done.has(frame.id)) continue;
    done.add(frame.id);
    const result = changesOf(frame);
    if (!result.changes.length && !result.removed.length && !result.added.length) continue;
    count++;
    figma.ui.postMessage({ name: result.form + '.lumifigma-changes.json', text: JSON.stringify(result, null, 2) });
  }
  figma.notify(!frames.length ? 'no imported form on this page' : count ? 'changes saved' : 'nothing changed');
}

let left = null;

figma.ui.onmessage = async (message) => {
  try {
    if (message.command === 'export') {
      exportChanges();
      return;
    }
    const doc = JSON.parse(message.text);
    if (doc.lumiFigma !== 1) throw new Error('not a lumi form export');
    const form = doc.form;
    const title = 32;
    if (left === null) left = figma.viewport.center.x - form.width / 2;
    const frame = box(figma.currentPage, form.name, left, figma.viewport.center.y - form.height / 2,
      form.width, form.height + title, WHITE, LINE, 8);
    left += form.width + 80;
    frame.clipsContent = true;
    const bar = box(frame, 'title bar', 0, 0, form.width, title, FACE, null, 0);
    await text(bar, form, form.text || form.name, 12, 0, form.width - 24, title, TEXT);
    const client = box(frame, 'client', 0, title, form.width, form.height, null, null, 0);
    for (const child of form.children) await draw(client, child);
    const parents = {};
    const note = (nodes, parent) => nodes.forEach((child) => {
      parents[child.name] = parent;
      note(child.children || [], child.name);
    });
    note(form.children, '');
    frame.setPluginData('lumiForm', JSON.stringify(
      { name: form.name, title: textOf(bar), width: form.width, height: form.height, parents }));
    figma.viewport.scrollAndZoomIntoView([frame]);
    figma.notify(message.name + ': ' + form.name);
  } catch (error) {
    figma.notify(message.name + ': ' + error.message, { error: true });
  }
};
