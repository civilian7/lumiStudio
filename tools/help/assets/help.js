// a link out of the help opens in the browser, not over the help
document.addEventListener('click', function (event) {
  var link = event.target.closest && event.target.closest('a[href]');
  if (link && /^https?:$/.test(link.protocol) && link.host !== location.host) link.target = '_blank';
}, true);

// Let the native dialog restore focus to the screenshot link on close.
(function () {
  const popup = document.querySelector('.help-picture');
  if (popup && popup.showModal) {
    const view = popup.querySelector('.help-picture__view');
    const picture = view.querySelector('img');
    const zoom = popup.querySelector('[data-zoom]');
    const zoomLabel = zoom.textContent;
    const caption = popup.querySelector('#help-caption');
    const bar = popup.querySelector('.help-picture__bar');
    let mode;
    function layout() {
      if (!popup.open || !picture.naturalWidth) return;
      const width = picture.naturalWidth / window.devicePixelRatio;
      const height = picture.naturalHeight / window.devicePixelRatio;
      const size = mode === 'double' ? width * 2 : width;
      popup.style.setProperty('--picture-size', size + 'px');
      const availableHeight = parseFloat(getComputedStyle(popup).maxHeight) - bar.offsetHeight - 16;
      const fit = Math.min(1, (popup.clientWidth - 16) / width, availableHeight / height);
      const enlarged = mode === 'double' || (mode === 'original' && fit < 1);
      zoom.textContent = enlarged ? zoom.dataset.fit : zoomLabel;
      view.classList.toggle('is-enlarged', enlarged);
      picture.style.width = mode === 'fit' && fit < 1 ? Math.max(1, Math.floor(width * fit)) + 'px' : '';
      const needsScroll = height * (mode === 'double' ? 2 : 1) > availableHeight && enlarged;
      popup.style.setProperty('--scrollbar', (needsScroll ? view.offsetWidth - view.clientWidth : 0) + 'px');
    }
    function toggleZoom() {
      mode = view.classList.contains('is-enlarged') ? 'fit' :
        picture.style.width ? 'original' : 'double';
      layout();
      view.scrollTo(0, 0);
      view.focus({ preventScroll: true });
    }
    picture.addEventListener('load', layout);
    window.addEventListener('resize', layout);
    new ResizeObserver(layout).observe(bar);
    document.querySelectorAll('.md-content__inner a[href$=".png"]').forEach(link => {
      const source = link.querySelector('img');
      if (!source) return;
      link.setAttribute('aria-haspopup', 'dialog');
      link.addEventListener('click', event => {
        if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
        event.preventDefault();
        event.stopPropagation();
        picture.src = link.href;
        picture.alt = caption.textContent = source.alt;
        popup.showModal();
        mode = 'original';
        layout();
        view.scrollTo(0, 0);
      });
    });
    zoom.addEventListener('click', toggleZoom);
    picture.addEventListener('click', toggleZoom);
    popup.querySelector('[data-close]').addEventListener('click', () => popup.close());
    popup.addEventListener('click', event => {
      if (event.target === popup || event.target === view) popup.close();
    });
  }

  // Escape dismisses the picture before the search or the WebView host.
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    if (popup && popup.open) {
      event.preventDefault();
      event.stopPropagation();
      popup.close();
      return;
    }
    const search = document.querySelector('[data-md-toggle=search]');
    if (!event.repeat && !(search && search.checked) && window.chrome && window.chrome.webview)
      window.chrome.webview.postMessage('lumi-close');
  }, true);
})();
