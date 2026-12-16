// Shows whether the NutriScan backend is awake.
// "no-cors" lets the check work without changing the backend: we only learn if the server answered.
var API = "https://nutriscan-api-3t22.onrender.com";
var el = document.getElementById("status");
var ctrl = new AbortController();
setTimeout(function () { ctrl.abort(); }, 70000);
fetch(API + "/health", { mode: "no-cors", signal: ctrl.signal })
  .then(function () { el.textContent = "online ✅"; })
  .catch(function () { el.textContent = "waking up or offline"; });
