// Copy buttons, checkpoint countdown, delete confirmations.
(function () {
  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) return navigator.clipboard.writeText(text);
    return new Promise(function (resolve, reject) {
      var ta = document.createElement("textarea");
      ta.value = text;
      ta.setAttribute("readonly", "");
      ta.style.position = "fixed";
      ta.style.opacity = "0";
      document.body.appendChild(ta);
      ta.select();
      try {
        document.execCommand("copy") ? resolve() : reject();
      } catch (e) {
        reject(e);
      }
      document.body.removeChild(ta);
    });
  }

  document.addEventListener("click", function (e) {
    var btn = e.target.closest("[data-copy]");
    if (!btn) return;
    var source = document.querySelector(btn.getAttribute("data-copy"));
    if (!source) return;
    var label = btn.querySelector("span") || btn;
    var original = label.textContent;
    copyText(source.textContent.trim()).then(
      function () {
        label.textContent = "Copied!";
        setTimeout(function () { label.textContent = original; }, 1600);
      },
      function () {
        var range = document.createRange();
        range.selectNodeContents(source);
        var sel = window.getSelection();
        sel.removeAllRanges();
        sel.addRange(range);
        label.textContent = "Select & copy";
      }
    );
  });

  document.addEventListener("submit", function (e) {
    var msg = e.target.getAttribute("data-confirm");
    if (msg && !window.confirm(msg)) e.preventDefault();
  });

  var ring = document.querySelector("[data-countdown]");
  if (ring) {
    var left = parseInt(ring.getAttribute("data-countdown"), 10);
    var num = ring.querySelector(".ring-num");
    var target = document.querySelector(ring.getAttribute("data-target"));
    var end = Date.now() + left * 1000;
    var timer = setInterval(function () {
      var remaining = Math.max(0, Math.ceil((end - Date.now()) / 1000));
      num.textContent = remaining;
      if (remaining === 0) {
        clearInterval(timer);
        target.classList.remove("is-disabled");
        target.removeAttribute("aria-disabled");
        target.textContent = target.getAttribute("data-ready-text");
      }
    }, 250);
  }
})();
