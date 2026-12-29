// Reads the words in a screenshot, and where they are, for render.mjs.

/** Lines of words, each [x, y, width, height, word], measured from the corner of the box. */
export function read(root, box = root.getBoundingClientRect()) {
  const lines = [], range = document.createRange(), nodes = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let block, line;
  while (nodes.nextNode()) {
    const { currentNode: node } = nodes;
    let around = node.parentElement;
    if (getComputedStyle(around).visibility === 'hidden') continue;
    while (/^(inline|contents)$/.test(getComputedStyle(around).display)) around = around.parentElement;
    for (const { 0: word, index } of node.data.matchAll(/\S+/g)) {
      range.setStart(node, index);
      range.setEnd(node, index + word.length);
      const [at] = range.getClientRects();
      if (!at?.width) continue;
      const [x, y, w, h] = [at.x - box.x, at.y - box.y, at.width, at.height], middle = [x + w / 2, y + h / 2];
      if (middle[0] < 0 || middle[1] < 0 || middle[0] > box.width || middle[1] > box.height) continue;
      if (around !== block || Math.abs(line.at(-1)[1] + line.at(-1)[3] / 2 - middle[1]) > h / 2) lines.push(line = []);
      block = around;
      line.push([...[x, y, w, h].map(Math.round), word]);
    }
  }
  return lines;
}
