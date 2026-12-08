(() => {
  "use strict";

  const TOKEN_KEY = "chancel.companion.token";
  const MODE_KEY = "chancel.companion.mode";

  const el = (id) => document.getElementById(id);

  const ui = {
    pairScreen: el("pair-screen"),
    companionScreen: el("companion-screen"),
    pairForm: el("pair-form"),
    pinInput: el("pin-input"),
    pairButton: el("pair-button"),
    pairError: el("pair-error"),
    connectionLabel: el("connection-label"),
    disconnected: el("disconnected-banner"),
    stageTab: el("stage-tab"),
    remoteTab: el("remote-tab"),
    unpairButton: el("unpair-button"),
    stageView: el("stage-view"),
    remoteView: el("remote-view"),
    stageSection: el("stage-section"),
    stageClock: el("stage-clock"),
    stageStatus: el("stage-status"),
    stageLines: el("stage-lines"),
    stageNext: el("stage-next"),
    stageNextLines: el("stage-next-lines"),
    stageTitle: el("stage-title"),
    stageSubtitle: el("stage-subtitle"),
    stageKey: el("stage-key"),
    remoteStatus: el("remote-status-pill"),
    remoteSection: el("remote-section"),
    remoteLines: el("remote-lines"),
    remoteFooter: el("remote-footer"),
    prevButton: el("prev-button"),
    nextButton: el("next-button"),
    blackButton: el("black-button"),
    clearButton: el("clear-button"),
    liveButton: el("live-button"),
  };

  let socket = null;
  let token = localStorage.getItem(TOKEN_KEY) || "";
  let mode = localStorage.getItem(MODE_KEY) === "remote" ? "remote" : "stage";
  let state = null;
  let paired = false;
  let reconnectTimer = null;
  let reconnectDelay = 1000;
  let pairTimeout = null;
  let countdownTimer = null;
  let wakeLock = null;
  let failedConnects = 0;

  function wsUrl() {
    const scheme = location.protocol === "https:" ? "wss:" : "ws:";
    return `${scheme}//${location.host}/ws`;
  }

  function send(payload) {
    if (!socket || socket.readyState !== WebSocket.OPEN) return false;
    socket.send(JSON.stringify(payload));
    return true;
  }

  function setMode(nextMode, notifyServer = true) {
    mode = nextMode === "remote" ? "remote" : "stage";
    localStorage.setItem(MODE_KEY, mode);

    const isRemote = mode === "remote";
    ui.stageTab.classList.toggle("active", !isRemote);
    ui.remoteTab.classList.toggle("active", isRemote);
    ui.stageTab.setAttribute("aria-selected", String(!isRemote));
    ui.remoteTab.setAttribute("aria-selected", String(isRemote));
    ui.stageView.classList.toggle("hidden", isRemote);
    ui.remoteView.classList.toggle("hidden", !isRemote);

    if (notifyServer && paired) {
      send({ type: "mode", mode });
    }
    render();
    if (!isRemote) {
      window.requestAnimationFrame(fitStageText);
    }
  }

  function showPairing(message = "") {
    paired = false;
    ui.companionScreen.classList.add("hidden");
    ui.pairScreen.classList.remove("hidden");
    ui.pairError.textContent = message;
    ui.pairButton.disabled = false;
    ui.pairButton.textContent = "Connect";
    window.setTimeout(() => ui.pinInput.focus(), 120);
  }

  function showCompanion() {
    ui.pairScreen.classList.add("hidden");
    ui.companionScreen.classList.remove("hidden");
    ui.connectionLabel.textContent = "Connected";
    ui.disconnected.classList.add("hidden");
    ui.pairError.textContent = "";
    render();
    keepAwake();
  }

  function connect() {
    if (
      socket &&
      (socket.readyState === WebSocket.OPEN ||
        socket.readyState === WebSocket.CONNECTING)
    ) {
      return;
    }

    socket = new WebSocket(wsUrl());

    socket.addEventListener("open", () => {
      reconnectDelay = 1000;
      failedConnects = 0;
      if (token) {
        send({ type: "resume", token, mode });
      }
    });

    socket.addEventListener("message", (event) => {
      let message;
      try {
        message = JSON.parse(event.data);
      } catch {
        return;
      }
      handleMessage(message);
    });

    socket.addEventListener("close", () => {
      socket = null;
      if (paired) {
        ui.disconnected.classList.remove("hidden");
      } else if (++failedConnects >= 3) {
        ui.pairError.textContent =
          "Can't reach Chancel. Make sure this device is on the same Wi-Fi.";
      }
      scheduleReconnect();
    });

    socket.addEventListener("error", () => {
      // The close event owns the retry path.
    });
  }

  function scheduleReconnect() {
    if (reconnectTimer) return;
    const delay = reconnectDelay;
    reconnectDelay = Math.min(reconnectDelay * 2, 10000);
    reconnectTimer = window.setTimeout(() => {
      reconnectTimer = null;
      connect();
    }, delay);
  }

  function handleMessage(message) {
    switch (message.type) {
      case "hello":
        if (!token) showPairing();
        break;
      case "paired":
        token = message.token || "";
        if (token) localStorage.setItem(TOKEN_KEY, token);
        paired = true;
        clearTimeout(pairTimeout);
        ui.pairButton.disabled = false;
        ui.pairButton.textContent = "Connect";
        showCompanion();
        setMode(mode, true);
        break;
      case "pairRequired":
        token = "";
        localStorage.removeItem(TOKEN_KEY);
        showPairing("Pairing expired. Enter the code again.");
        break;
      case "state":
        state = message.state;
        render();
        break;
      case "error":
        clearTimeout(pairTimeout);
        ui.pairButton.disabled = false;
        ui.pairButton.textContent = "Connect";
        if (!paired) {
          ui.pinInput.value = "";
          ui.pairError.textContent =
            message.message || "That code did not match. Try again.";
          ui.pinInput.focus();
        } else {
          ui.disconnected.textContent =
            message.message || "Connection error. Reconnecting…";
          ui.disconnected.classList.remove("hidden");
        }
        break;
      case "pong":
        break;
      default:
        break;
    }
  }

  function statusInfo() {
    if (!state) return { label: "STANDBY", className: "standby" };
    if (state.isBlack) return { label: "SCREEN BLACK", className: "black" };
    if (state.isClear) return { label: "SCREEN CLEAR", className: "clear" };
    if (state.isLive) return { label: "ON AIR", className: "" };
    return { label: "STANDBY", className: "standby" };
  }

  function updateClock() {
    const now = new Date();
    ui.stageClock.textContent = now.toLocaleTimeString([], {
      hour: "2-digit",
      minute: "2-digit",
    });
  }

  function labelFor(contentType) {
    switch (contentType) {
      case "song":
        return "SONG";
      case "scripture":
        return "SCRIPTURE";
      case "countdown":
        return "COUNTDOWN";
      case "splash":
        return "WELCOME";
      case "media":
        return "MEDIA";
      case "photo":
        return "PHOTO";
      case "video":
        return "VIDEO";
      default:
        return "READY";
    }
  }

  function render() {
    if (!state) return;

    const status = statusInfo();
    for (const pill of [ui.stageStatus, ui.remoteStatus]) {
      pill.textContent = status.label;
      pill.className = `status-pill ${status.className}`.trim();
    }

    const section = state.section || labelFor(state.contentType);
    ui.stageSection.textContent = section;
    ui.remoteSection.textContent = section;

    ui.stageTitle.textContent = state.title || "Chancel";
    ui.stageSubtitle.textContent = state.subtitle || "";

    if (state.key) {
      ui.stageKey.textContent = `KEY ${state.key}`;
      ui.stageKey.classList.remove("hidden");
    } else {
      ui.stageKey.classList.add("hidden");
    }

    if (state.contentType === "countdown") {
      stopCountdown();
      ui.stageNext.classList.add("hidden");
      ui.stageNextLines.replaceChildren();
      startCountdown();
    } else {
      stopCountdown();
      renderRows(ui.stageLines, visibleRows());
      renderRows(ui.remoteLines, visibleRows());
      window.requestAnimationFrame(fitStageText);
      if (state.nextLines && state.nextLines.length > 0) {
        ui.stageNext.classList.remove("hidden");
        renderRows(ui.stageNextLines, state.nextLines);
      } else {
        ui.stageNext.classList.add("hidden");
        ui.stageNextLines.replaceChildren();
      }
    }

    ui.remoteFooter.textContent = remoteFooterText();

    ui.blackButton.classList.toggle("active", Boolean(state.isBlack));
    ui.clearButton.classList.toggle("active", Boolean(state.isClear));
    ui.liveButton.classList.toggle("active", Boolean(state.isLive));
    ui.liveButton.textContent = state.isLive ? "On Air" : "Go Live";

    const canAdvance =
      state.contentType === "song" || state.contentType === "scripture";
    ui.prevButton.disabled = !canAdvance;
    ui.nextButton.disabled = !canAdvance;
  }

  function visibleRows() {
    if (state.lines && state.lines.length > 0) return state.lines;
    if (state.contentType === "photo") {
      return [{ text: "Photo", translation: "", repeat: 1 }];
    }
    if (state.contentType === "video") {
      return [{ text: "Video", translation: "", repeat: 1 }];
    }
    if (state.contentType === "splash") {
      return [{ text: state.title || "Welcome", translation: "", repeat: 1 }];
    }
    return [{ text: state.title || labelFor(state.contentType), translation: "", repeat: 1 }];
  }

  function renderRows(container, rows) {
    container.replaceChildren();
    for (const row of rows || []) {
      const line = document.createElement("div");
      line.className = "line";

      const text = document.createElement("span");
      text.className = "line-text";
      text.textContent = row.text || "";
      line.appendChild(text);

      if (row.translation) {
        const translation = document.createElement("span");
        translation.className = "line-translation";
        translation.textContent = row.translation;
        line.appendChild(translation);
      }

      if (row.repeat && row.repeat > 1) {
        const repeat = document.createElement("span");
        repeat.className = "repeat";
        repeat.textContent = `×${row.repeat}`;
        line.appendChild(repeat);
      }

      container.appendChild(line);
    }
  }

  /// Shrinks the stage lyric until the current slide fits above the next-line
  /// panel. Long scripture passages otherwise clipped at phone width.
  function fitStageText() {
    if (!state || state.contentType === "countdown") return;
    const container = ui.stageLines;
    const line = container.querySelector(".line-text");
    if (!line || container.clientHeight <= 0) return;

    container.style.removeProperty("--stage-font");
    let size = parseFloat(window.getComputedStyle(line).fontSize);
    let guard = 0;
    while (
      container.scrollHeight > container.clientHeight + 1 &&
      size > 18 &&
      guard < 40
    ) {
      size -= 1;
      container.style.setProperty("--stage-font", `${size}px`);
      guard++;
    }
  }

  function remoteFooterText() {
    if (state.contentType === "countdown") {
      return state.subtitle || "Service starts soon";
    }
    const parts = [];
    if (state.title) parts.push(state.title);
    if (state.subtitle) parts.push(state.subtitle);
    if (state.key) parts.push(`Key ${state.key}`);
    if (state.totalSlides > 1) {
      parts.push(`${state.slideIndex + 1} / ${state.totalSlides}`);
    }
    return parts.join(" • ");
  }

  function stopCountdown() {
    if (countdownTimer) {
      window.clearInterval(countdownTimer);
      countdownTimer = null;
    }
  }

  function startCountdown() {
    if (state.contentType !== "countdown") return;
    updateCountdown();
    countdownTimer = window.setInterval(updateCountdown, 1000);
  }

  function countdownSeconds() {
    const target = Number(state.countdownTargetEpochMs || 0);
    if (target > 0) {
      return Math.round((target - Date.now()) / 1000);
    }
    return Number(state.countdownRemainingSeconds || 0);
  }

  function formatCountdown(totalSeconds) {
    const safe = Math.max(0, Math.abs(totalSeconds));
    const hours = Math.floor(safe / 3600);
    const minutes = Math.floor((safe % 3600) / 60);
    const seconds = safe % 60;
    const mm = String(minutes).padStart(2, "0");
    const ss = String(seconds).padStart(2, "0");
    return hours > 0 ? `${hours}:${mm}:${ss}` : `${mm}:${ss}`;
  }

  function updateCountdown() {
    if (!state || state.contentType !== "countdown") return;
    const remaining = countdownSeconds();
    const finished = remaining <= 0;
    const timeText = formatCountdown(remaining);
    const message = finished ? state.countdownEndMessage || "" : state.subtitle || "";
    for (const container of [ui.stageLines, ui.remoteLines]) {
      container.replaceChildren();
      const time = document.createElement("div");
      time.className = "countdown-time";
      time.textContent = timeText;
      container.appendChild(time);
      if (message) {
        const note = document.createElement("div");
        note.className = "countdown-message";
        note.textContent = message;
        container.appendChild(note);
      }
    }
  }

  async function keepAwake() {
    if (!("wakeLock" in navigator) || wakeLock) return;
    try {
      wakeLock = await navigator.wakeLock.request("screen");
      wakeLock.addEventListener("release", () => {
        wakeLock = null;
      });
    } catch {
      // Wake Lock needs a secure context on some browsers; the stage device
      // can still be set to stay awake manually.
    }
  }

  function unpair() {
    token = "";
    paired = false;
    state = null;
    localStorage.removeItem(TOKEN_KEY);
    if (socket) {
      try {
        socket.close();
      } catch {
        // ignore
      }
      socket = null;
    }
    showPairing("Unpaired. Enter the code to reconnect.");
  }

  ui.pairForm.addEventListener("submit", (event) => {
    event.preventDefault();
    const pin = ui.pinInput.value.replace(/\D/g, "").slice(0, 4);
    ui.pinInput.value = pin;
    if (pin.length !== 4) {
      ui.pairError.textContent = "Enter the four-digit code from Chancel.";
      ui.pinInput.focus();
      return;
    }

    ui.pairError.textContent = "";
    ui.pairButton.disabled = true;
    ui.pairButton.textContent = "Connecting…";

    if (!send({ type: "pair", pin, mode })) {
      ui.pairButton.disabled = false;
      ui.pairButton.textContent = "Connect";
      ui.pairError.textContent = "Not connected to Chancel. Retrying…";
      scheduleReconnect();
      return;
    }

    clearTimeout(pairTimeout);
    pairTimeout = window.setTimeout(() => {
      ui.pairButton.disabled = false;
      ui.pairButton.textContent = "Connect";
      ui.pairError.textContent = "No response. Check the code and try again.";
    }, 8000);
  });

  ui.pinInput.addEventListener("input", () => {
    ui.pinInput.value = ui.pinInput.value.replace(/\D/g, "").slice(0, 4);
  });

  ui.stageTab.addEventListener("click", () => setMode("stage"));
  ui.remoteTab.addEventListener("click", () => setMode("remote"));
  ui.unpairButton.addEventListener("click", unpair);

  ui.prevButton.addEventListener("click", () => send({ type: "command", action: "prev" }));
  ui.nextButton.addEventListener("click", () => send({ type: "command", action: "next" }));
  ui.blackButton.addEventListener("click", () => send({ type: "command", action: "black" }));
  ui.clearButton.addEventListener("click", () => send({ type: "command", action: "clear" }));
  ui.liveButton.addEventListener("click", () => send({ type: "command", action: "live" }));

  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") {
      keepAwake();
      if (!socket) connect();
    }
  });

  window.addEventListener("resize", () => {
    window.requestAnimationFrame(fitStageText);
  });

  setMode(mode, false);
  updateClock();
  window.setInterval(updateClock, 30000);
  if (token) {
    ui.connectionLabel.textContent = "Connecting…";
  }
  connect();
})();
