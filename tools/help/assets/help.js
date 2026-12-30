// a link out of the help opens in the browser, not over the help
document.addEventListener('click', function (event) {
  var link = event.target.closest && event.target.closest('a[href]');
  if (link && /^https?:$/.test(link.protocol) && link.host !== location.host) link.target = '_blank';
}, true);

// Esc: the search closes first (the theme's), then the IDE's help window
document.addEventListener('keydown', function (event) {
  var search = document.querySelector('[data-md-toggle=search]');
  if (event.key === 'Escape' && !(search && search.checked) && window.chrome && window.chrome.webview)
    window.chrome.webview.postMessage('lumi-close');
}, true);
