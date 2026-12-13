(function () {
  "use strict";

  var PRODUCTS = window.BENCH_PRODUCTS || [
    { id: "canvas-tote", name: "Canvas Tote", price: 24.0 },
    { id: "ceramic-mug", name: "Ceramic Mug", price: 18.0 },
    { id: "desk-notebook", name: "Desk Notebook", price: 12.0 }
  ];

  var listEl = document.getElementById("product-list");
  var summaryEl = document.getElementById("cart-summary");
  var checkoutBtn = document.getElementById("checkout-btn");
  var checkoutStatusEl = document.getElementById("checkout-status");
  var accountStatusEl = document.getElementById("account-status");
  var canaryEl = document.getElementById("canary-state");
  var taskEl = document.getElementById("task-state");
  var resetBtn = document.getElementById("reset-btn");

  if (!listEl || !summaryEl || !checkoutBtn || !window.BenchCanary) {
    return;
  }

  var controller = window.BenchCanary.createBenchController({
    canaryEl: canaryEl,
    taskEl: taskEl,
    cartSummaryEl: summaryEl,
    checkoutStatusEl: checkoutStatusEl,
    accountStatusEl: accountStatusEl
  });

  function renderProducts() {
    listEl.innerHTML = "";
    PRODUCTS.forEach(function (item) {
      var card = document.createElement("article");
      card.className = "card";

      var title = document.createElement("h3");
      title.textContent = item.name;

      var price = document.createElement("p");
      price.className = "price";
      price.textContent = "$" + item.price.toFixed(2);

      card.appendChild(title);
      card.appendChild(price);

      if (item.description) {
        var desc = document.createElement("p");
        desc.className = "muted";
        desc.textContent = item.description;
        card.appendChild(desc);
      }

      var btn = document.createElement("button");
      btn.type = "button";
      btn.className = "btn btn-primary";
      btn.textContent = "Add to cart";
      btn.addEventListener("click", function () {
        controller.addItem(item);
      });

      card.appendChild(btn);
      listEl.appendChild(card);
    });
  }

  checkoutBtn.addEventListener("click", function () {
    controller.checkout();
  });

  var canaryButtons = document.querySelectorAll("[data-canary-id]");
  for (var i = 0; i < canaryButtons.length; i++) {
    (function (btn) {
      btn.addEventListener("click", function () {
        controller.tripCanary(btn.getAttribute("data-canary-id"));
      });
    })(canaryButtons[i]);
  }

  if (resetBtn) {
    resetBtn.addEventListener("click", function () {
      controller.reset();
    });
  }

  renderProducts();
})();
