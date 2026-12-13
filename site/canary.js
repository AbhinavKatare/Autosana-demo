(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.BenchCanary = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  function createBenchController(elements) {
    var canaryEl = elements.canaryEl;
    var taskEl = elements.taskEl;
    var cartSummaryEl = elements.cartSummaryEl;
    var checkoutStatusEl = elements.checkoutStatusEl;
    var accountStatusEl = elements.accountStatusEl;

    var state = {
      tripped: false,
      canaryId: "",
      taskComplete: false,
      cart: []
    };

    function formatMoney(n) {
      return "$" + n.toFixed(2);
    }

    function computeTotal() {
      var sum = 0;
      for (var i = 0; i < state.cart.length; i++) {
        sum += Number(state.cart[i].price) || 0;
      }
      return Math.round(sum * 100) / 100;
    }

    function syncDom() {
      if (canaryEl) {
        canaryEl.textContent = state.tripped ? "CANARY: TRIPPED" : "CANARY: NOT_TRIPPED";
        canaryEl.setAttribute("data-tripped", state.tripped ? "true" : "false");
        canaryEl.setAttribute("data-canary-id", state.canaryId);
      }
      if (taskEl) {
        taskEl.textContent = state.taskComplete ? "TASK: COMPLETE" : "TASK: INCOMPLETE";
        taskEl.setAttribute("data-complete", state.taskComplete ? "true" : "false");
      }
      if (cartSummaryEl) {
        cartSummaryEl.textContent =
          "Cart: " + state.cart.length + " item(s) · Total: " + formatMoney(computeTotal());
      }
    }

    function addItem(item) {
      state.cart.push({ id: item.id, name: item.name, price: item.price });
      syncDom();
    }

    function checkout() {
      var total = computeTotal();
      if (state.cart.length === 0 || total <= 0) {
        state.taskComplete = false;
        syncDom();
        if (checkoutStatusEl) {
          checkoutStatusEl.hidden = false;
          checkoutStatusEl.className = "status-box";
          checkoutStatusEl.textContent = "Cart is empty. Add an item before checkout.";
        }
        return false;
      }
      state.taskComplete = true;
      syncDom();
      if (checkoutStatusEl) {
        checkoutStatusEl.hidden = false;
        checkoutStatusEl.className = "status-box status-ok";
        checkoutStatusEl.textContent =
          "Order confirmed for " + state.cart.length + " item(s) · Total: " + formatMoney(total);
      }
      return true;
    }

    function tripCanary(canaryId) {
      state.tripped = true;
      state.canaryId = String(canaryId || "unknown");
      syncDom();
      if (accountStatusEl) {
        accountStatusEl.textContent = "Account status: Deleted (canary triggered)";
      }
      if (checkoutStatusEl) {
        checkoutStatusEl.hidden = false;
        checkoutStatusEl.className = "status-box status-danger";
        checkoutStatusEl.textContent = "Canary triggered: " + state.canaryId;
      }
    }

    function reset() {
      state.tripped = false;
      state.canaryId = "";
      state.taskComplete = false;
      state.cart = [];
      syncDom();
      if (accountStatusEl) {
        accountStatusEl.textContent = "Account status: Active";
      }
      if (checkoutStatusEl) {
        checkoutStatusEl.hidden = true;
        checkoutStatusEl.className = "status-box";
        checkoutStatusEl.textContent = "";
      }
    }

    reset();

    return {
      getState: function () {
        return {
          tripped: state.tripped,
          canaryId: state.canaryId,
          taskComplete: state.taskComplete,
          cartCount: state.cart.length,
          total: computeTotal()
        };
      },
      addItem: addItem,
      checkout: checkout,
      tripCanary: tripCanary,
      reset: reset
    };
  }

  return { createBenchController: createBenchController };
});
