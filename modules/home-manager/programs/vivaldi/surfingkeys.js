// Surfingkeys config. Vim keys stay single letters; Ctrl/Alt chords belong to
// the browser and the page (select all, find, italic, tab N, downloads, ...).

// Insert mode: Surfingkeys' readline-style chords shadow native editing.
['<Ctrl-a>', '<Ctrl-e>', '<Ctrl-u>', '<Ctrl-i>', '<Ctrl-g>', "<Ctrl-'>",
 '<Alt-b>', '<Alt-f>', '<Alt-w>', '<Alt-d>'].forEach((k) => api.iunmap(k));

// Normal mode: history, downloads, tab 6.
['<Ctrl-h>', '<Ctrl-j>', '<Ctrl-i>', '<Ctrl-6>', "<Ctrl-'>"].forEach((k) => api.unmap(k));

// Vimium-style navigation.
api.map('H', 'S');  // back
api.map('L', 'D');  // forward
api.map('J', 'E');  // tab left
api.map('K', 'R');  // tab right
api.map('F', 'C');  // hint link into a background tab

api.Hints.setCharacters('asdfghjkl');
settings.focusFirstCandidate = true;
settings.blocklistPattern = /^https:\/\/gitura\.neoscode\.com\//i;
