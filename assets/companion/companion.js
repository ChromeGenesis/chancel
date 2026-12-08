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
    stageMessage: el("stage-message"),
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
    remoteMessage: el("remote-message"),
    remoteMessageText: el("remote-message-text"),
    remoteMessageClear: el("remote-message-clear"),
    prevButton: el("prev-button"),
    nextButton: el("next-button"),
    blackButton: el("black-button"),
    clearButton: el("clear-button"),
    liveButton: el("live-button"),
    jumpButton: el("jump-button"),
    messageButton: el("message-button"),
    splashButton: el("splash-button"),
    nextCue: el("next-cue"),
    songSearch: el("song-search"),
    songSearchState: el("song-search-state"),
    songResults: el("song-results"),
    songDetail: el("song-detail"),
    songBack: el("song-back"),
    songDetailTitle: el("song-detail-title"),
    songDetailMeta: el("song-detail-meta"),
    songProject: el("song-project"),
    songSlides: el("song-slides"),
    bibleSearch: el("bible-search"),
    bibleSearchState: el("bible-search-state"),
    bibleResults: el("bible-results"),
    bibleCurrentChapter: el("bible-current-chapter"),
    bibleChapter: el("bible-chapter"),
    bibleBack: el("bible-back"),
    bibleChapterTitle: el("bible-chapter-title"),
    bibleChapterMeta: el("bible-chapter-meta"),
    bibleVerses: el("bible-verses"),
    planTitle: el("plan-title"),
    planMeta: el("plan-meta"),
    planPrev: el("plan-prev"),
    planNext: el("plan-next"),
    planState: el("plan-state"),
    planItems: el("plan-items"),
    jumpSheet: el("jump-sheet"),
    jumpTitle: el("jump-title"),
    jumpList: el("jump-list"),
    jumpClose: el("jump-close"),
    messageSheet: el("message-sheet"),
    messageInput: el("message-input"),
    messageSend: el("message-send"),
    messageClear: el("message-clear"),
    messageClose: el("message-close"),
  };

  const tabs = Array.from(document.querySelectorAll(".remote-tab"));
  const panes = {
    now: el("remote-now"),
    songs: el("remote-songs"),
    bible: el("remote-bible"),
    plan: el("remote-plan"),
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

  let remotePane = "now";
  let requestSeq = 0;
  let lastSongSearch = 0;
  let lastSongRequest = 0;
  let lastBibleSearch = 0;
  let lastChapterRequest = 0;
  let lastPlanRequest = 0;
  let songSearchTimer = null;
  let bibleSearchTimer = null;
  let planRefreshTimer = null;
  let songDetail = null;
  let chapterDetail = null;
  let jumpPending = false;
  let lastPlanSignature = "";

  function wsUrl() {
    const scheme = location.protocol === "https:" ? "wss:" : "ws:";
    return `${scheme}//${location.host}/ws`;
  }

  function send(payload) {
    if (!socket || socket.readyState !== WebSocket.OPEN) return false;
    socket.send(JSON.stringify(payload));
    return true;
  }

  function command(action, extra = {}) {
    send({ type: "command", action, ...extra });
  }

  function nextRequestId() {
    requestSeq += 1;
    return requestSeq;
  }

  function make(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  function clear(node) {
    node.replaceChildren();
  }

  function currentTranslation() {
    if (state && state.contentType === "scripture" && state.subtitle) {
      return state.subtitle;
    }
    return "";
  }

  function setRemotePane(pane) {
    if (!panes[pane]) return;
    remotePane = pane;
    for (const tab of tabs) {
      tab.classList.toggle("active", tab.dataset.pane === pane);
    }
    for (const [key, node] of Object.entries(panes)) {
      node.classList.toggle("hidden", key !== pane);
    }
    if (pane === "plan") {
      lastPlanSignature = "";
      loadPlan();
    }
    if (pane === "bible") {
      updateBibleCurrentChapterButton();
    }
    if (pane === "songs") {
      window.setTimeout(() => ui.songSearch.focus(), 100);
    }
  }

  function showSheet(name) {
    const sheet = el(`${name}-sheet`);
    if (sheet) sheet.classList.remove("hidden");
  }

  function hideSheet(name) {
    const sheet = el(`${name}-sheet`);
    if (sheet) sheet.classList.add("hidden");
  }

  function hideAllSheets() {
    hideSheet("jump");
    hideSheet("message");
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

    if (!isRemote) {
      hideAllSheets();
    } else {
      setRemotePane(remotePane);
    }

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
    setRemotePane(remotePane);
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
      case "searchSongsResult":
        if (message.requestId === lastSongSearch) {
          renderSongResults(message.results);
        }
        break;
      case "songResult":
        if (message.requestId === lastSongRequest) {
          ui.songSearchState.textContent = "";
          renderSongDetail(message.song);
        }
        break;
      case "bibleSearchResult":
        if (message.requestId === lastBibleSearch) {
          renderBibleResults(message.results);
        }
        break;
      case "chapterResult":
        if (message.requestId === lastChapterRequest) {
          renderChapter(message);
        }
        break;
      case "planResult":
        if (message.requestId === lastPlanRequest) {
          renderPlan(message.plan);
        }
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

    ui.stageMessage.textContent = state.stageMessage || "";
    ui.stageMessage.classList.toggle("hidden", !state.stageMessage);
    ui.remoteMessage.classList.toggle("hidden", !state.stageMessage);
    ui.remoteMessageText.textContent = state.stageMessage || "";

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

    if (state.nextCueTitle) {
      ui.nextCue.classList.remove("hidden");
      clear(ui.nextCue);
      ui.nextCue.append(
        make("span", "", "NEXT: "),
        make("strong", "", state.nextCueTitle),
      );
    } else {
      ui.nextCue.classList.add("hidden");
    }

    updateBibleCurrentChapterButton();
    if (songDetail && !ui.songDetail.classList.contains("hidden")) {
      renderSongSlides(songDetail);
    }
    if (
      !jumpPending &&
      chapterDetail &&
      !ui.bibleChapter.classList.contains("hidden")
    ) {
      renderChapter(chapterDetail);
    }

    if (remotePane === "plan") {
      const signature = [
        state.activeCueId,
        state.isLive,
        state.isBlack,
        state.isClear,
        state.contentType,
        state.title,
        state.slideIndex,
        state.verse,
      ].join("|");
      if (signature !== lastPlanSignature) {
        lastPlanSignature = signature;
        window.clearTimeout(planRefreshTimer);
        planRefreshTimer = window.setTimeout(loadPlan, 500);
      }
    }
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
    return [
      {
        text: state.title || labelFor(state.contentType),
        translation: "",
        repeat: 1,
      },
    ];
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
    const message = finished
      ? state.countdownEndMessage || ""
      : state.subtitle || "";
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

  // ── Songs ──────────────────────────────────────────────────────────────

  function songSearchChanged() {
    if (!ui.songDetail.classList.contains("hidden")) {
      ui.songDetail.classList.add("hidden");
      ui.songResults.classList.remove("hidden");
      songDetail = null;
    }
    window.clearTimeout(songSearchTimer);
    songSearchTimer = window.setTimeout(runSongSearch, 300);
  }

  function runSongSearch() {
    const query = ui.songSearch.value.trim();
    clear(ui.songResults);
    if (query.length < 2) {
      ui.songSearchState.textContent = query.length ? "Keep typing…" : "";
      return;
    }
    lastSongSearch = nextRequestId();
    ui.songSearchState.textContent = "Searching…";
    send({ type: "searchSongs", requestId: lastSongSearch, query });
  }

  function renderSongResults(results) {
    clear(ui.songResults);
    if (!results || results.length === 0) {
      ui.songSearchState.textContent = "No songs found.";
      return;
    }
    ui.songSearchState.textContent = `${results.length} result${
      results.length === 1 ? "" : "s"
    }`;
    for (const song of results) {
      const button = make("button", "result-item");
      button.type = "button";
      const main = make("span", "result-main");
      main.appendChild(make("span", "result-title", song.title));
      main.appendChild(
        make(
          "span",
          "result-sub",
          [song.artist, song.key ? `Key ${song.key}` : ""]
            .filter(Boolean)
            .join(" • "),
        ),
      );
      button.appendChild(main);
      if (song.key) {
        const badge = make("span", "result-badge", song.key);
        badge.setAttribute("aria-hidden", "true");
        button.appendChild(badge);
      }
      button.addEventListener("click", () => loadSong(song));
      ui.songResults.appendChild(button);
    }
  }

  function loadSong(song) {
    lastSongRequest = nextRequestId();
    ui.songSearchState.textContent = "Loading song…";
    send({
      type: "getSong",
      requestId: lastSongRequest,
      songId: song.id,
      title: song.title,
      artist: song.artist,
      key: song.key,
    });
  }

  function renderSongDetail(song) {
    if (!song) {
      ui.songSearchState.textContent = "That song could not be loaded.";
      return;
    }
    songDetail = song;
    ui.songResults.classList.add("hidden");
    ui.songDetail.classList.remove("hidden");
    ui.songSearchState.textContent = "";
    ui.songDetailTitle.textContent = song.title || "Song";
    ui.songDetailMeta.textContent = [
      song.artist,
      song.key ? `Key ${song.key}` : "",
    ]
      .filter(Boolean)
      .join(" • ");
    ui.songProject.disabled = !(song.slides && song.slides.length);
    renderSongSlides(song);
  }

  function renderSongSlides(song) {
    clear(ui.songSlides);
    for (const slide of song.slides || []) {
      const button = make("button", "jump-item");
      button.type = "button";
      if (
        state &&
        state.contentType === "song" &&
        state.songId === song.id &&
        state.slideIndex === slide.index
      ) {
        button.classList.add("live");
      }
      button.appendChild(
        make(
          "span",
          "jump-label",
          slide.section || `Slide ${Number(slide.index) + 1}`,
        ),
      );
      button.appendChild(make("span", "jump-text", slide.text || ""));
      button.addEventListener("click", () => {
        command("jumpSongSlide", {
          songId: song.id,
          title: song.title,
          artist: song.artist,
          key: song.key,
          slideIndex: slide.index,
        });
      });
      ui.songSlides.appendChild(button);
    }
    if (!ui.songSlides.children.length) {
      ui.songSlides.appendChild(
        make("div", "search-state", "This song has no slides."),
      );
    }
  }

  function showSongResults() {
    songDetail = null;
    ui.songDetail.classList.add("hidden");
    ui.songResults.classList.remove("hidden");
    ui.songSearch.focus();
  }

  // ── Bible ──────────────────────────────────────────────────────────────

  function bibleSearchChanged() {
    if (!ui.bibleChapter.classList.contains("hidden")) {
      ui.bibleChapter.classList.add("hidden");
      ui.bibleResults.classList.remove("hidden");
      chapterDetail = null;
    }
    window.clearTimeout(bibleSearchTimer);
    bibleSearchTimer = window.setTimeout(runBibleSearch, 300);
  }

  function runBibleSearch() {
    const query = ui.bibleSearch.value.trim();
    clear(ui.bibleResults);
    if (query.length < 2) {
      ui.bibleSearchState.textContent = query.length ? "Keep typing…" : "";
      return;
    }
    lastBibleSearch = nextRequestId();
    ui.bibleSearchState.textContent = "Searching…";
    send({
      type: "searchBible",
      requestId: lastBibleSearch,
      query,
      translation: currentTranslation(),
    });
  }

  function renderBibleResults(results) {
    clear(ui.bibleResults);
    if (!results || results.length === 0) {
      ui.bibleSearchState.textContent = "No verses found.";
      return;
    }
    ui.bibleSearchState.textContent = `${results.length} result${
      results.length === 1 ? "" : "s"
    }`;
    for (const verse of results) {
      const button = make("button", "result-item");
      button.type = "button";
      const main = make("span", "result-main");
      main.appendChild(make("span", "result-title", verse.reference));
      main.appendChild(make("span", "result-sub", verse.text));
      button.appendChild(main);
      if (verse.translation) {
        button.appendChild(make("span", "result-badge", verse.translation));
      }
      button.addEventListener("click", () => {
        command("selectVerse", {
          reference: verse.reference,
          translation: verse.translation,
        });
      });
      ui.bibleResults.appendChild(button);
    }
  }

  function updateBibleCurrentChapterButton() {
    if (
      state &&
      state.contentType === "scripture" &&
      state.book &&
      state.chapter > 0
    ) {
      ui.bibleCurrentChapter.textContent = `Browse ${state.book} ${state.chapter}`;
      ui.bibleCurrentChapter.classList.remove("hidden");
    } else {
      ui.bibleCurrentChapter.classList.add("hidden");
    }
  }

  function loadChapter(book, chapter, translation, forJump = false) {
    if (!book || !chapter) return;
    lastChapterRequest = nextRequestId();
    jumpPending = forJump;
    if (forJump) {
      ui.jumpTitle.textContent = `${book} ${chapter}`;
      clear(ui.jumpList);
      ui.jumpList.appendChild(make("div", "search-state", "Loading verses…"));
      showSheet("jump");
    } else {
      ui.bibleSearchState.textContent = "Loading chapter…";
    }
    send({
      type: "getChapter",
      requestId: lastChapterRequest,
      book,
      chapter,
      translation: translation || currentTranslation(),
    });
  }

  function renderChapter(result) {
    if (jumpPending) {
      jumpPending = false;
      renderJumpVerses(result);
      return;
    }
    chapterDetail = result;
    ui.bibleResults.classList.add("hidden");
    ui.bibleCurrentChapter.classList.add("hidden");
    ui.bibleChapter.classList.remove("hidden");
    ui.bibleSearchState.textContent = "";
    ui.bibleChapterTitle.textContent = `${result.book} ${result.chapter}`;
    ui.bibleChapterMeta.textContent = result.translation || "";
    renderBibleVerses(result);
  }

  function renderBibleVerses(result) {
    clear(ui.bibleVerses);
    for (const verse of result.verses || []) {
      const button = make("button", "jump-item");
      button.type = "button";
      if (
        state &&
        state.contentType === "scripture" &&
        state.book === result.book &&
        state.chapter === result.chapter &&
        state.verse === verse.verse
      ) {
        button.classList.add("live");
      }
      button.appendChild(make("span", "jump-label", String(verse.verse)));
      button.appendChild(make("span", "jump-text", verse.text || ""));
      button.addEventListener("click", () => {
        command("selectVerse", {
          reference: verse.reference,
          translation: result.translation,
        });
      });
      ui.bibleVerses.appendChild(button);
    }
    if (!ui.bibleVerses.children.length) {
      ui.bibleVerses.appendChild(
        make("div", "search-state", "No verses in this chapter."),
      );
    }
  }

  function renderJumpVerses(result) {
    clear(ui.jumpList);
    ui.jumpTitle.textContent = `${result.book} ${result.chapter}`;
    for (const verse of result.verses || []) {
      const button = make("button", "jump-item");
      button.type = "button";
      if (
        state &&
        state.contentType === "scripture" &&
        state.book === result.book &&
        state.chapter === result.chapter &&
        state.verse === verse.verse
      ) {
        button.classList.add("live");
      }
      button.appendChild(make("span", "jump-label", String(verse.verse)));
      button.appendChild(make("span", "jump-text", verse.text || ""));
      button.addEventListener("click", () => {
        command("selectVerse", {
          reference: verse.reference,
          translation: result.translation,
        });
        hideSheet("jump");
      });
      ui.jumpList.appendChild(button);
    }
    if (!ui.jumpList.children.length) {
      ui.jumpList.appendChild(
        make("div", "search-state", "No verses in this chapter."),
      );
    }
  }

  function showBibleResults() {
    chapterDetail = null;
    ui.bibleChapter.classList.add("hidden");
    ui.bibleResults.classList.remove("hidden");
    updateBibleCurrentChapterButton();
    ui.bibleSearch.focus();
  }

  // ── Plan ───────────────────────────────────────────────────────────────

  function loadPlan() {
    lastPlanRequest = nextRequestId();
    ui.planState.textContent = "Loading run sheet…";
    send({ type: "getPlan", requestId: lastPlanRequest });
  }

  function renderPlan(plan) {
    clear(ui.planItems);
    ui.planTitle.textContent = plan.title || "Order of Service";
    ui.planMeta.textContent = [
      plan.date,
      plan.leader,
      plan.remainingMinutes ? `${plan.remainingMinutes} min left` : "",
    ]
      .filter(Boolean)
      .join(" • ");
    ui.planState.textContent =
      plan.items && plan.items.length ? "" : "No cues in the active plan.";

    for (const item of plan.items || []) {
      const row = make("div", "plan-item");
      if (item.isLive || item.id === state?.activeCueId) {
        row.classList.add("live");
      }
      if (item.isCompleted) row.classList.add("done");

      const done = make("button", "plan-done", item.isCompleted ? "✓" : "");
      done.type = "button";
      done.setAttribute(
        "aria-label",
        item.isCompleted ? "Mark cue not done" : "Mark cue done",
      );
      if (item.isCompleted) done.classList.add("done");
      done.addEventListener("click", (event) => {
        event.stopPropagation();
        command("toggleCueDone", { cueId: item.id });
        window.setTimeout(loadPlan, 450);
      });
      row.appendChild(done);

      const fireButton = make("button", "plan-fire");
      fireButton.type = "button";
      const main = make("span", "plan-main");
      main.appendChild(make("span", "plan-type", item.type || "cue"));
      main.appendChild(make("span", "plan-title", item.title || ""));
      if (item.subtitle) {
        main.appendChild(make("span", "plan-sub", item.subtitle));
      }
      fireButton.appendChild(main);
      fireButton.appendChild(
        make("span", "plan-duration", `${item.durationMinutes || 0}m`),
      );

      const fire = () => {
        command("fireCue", { cueId: item.id });
        window.setTimeout(loadPlan, 650);
      };
      fireButton.addEventListener("click", fire);
      row.appendChild(fireButton);
      ui.planItems.appendChild(row);
    }
  }

  // ── Jump and message sheets ────────────────────────────────────────────

  function openJump() {
    if (!state) return;
    if (
      state.contentType === "song" &&
      state.songSlides &&
      state.songSlides.length
    ) {
      ui.jumpTitle.textContent = state.title || "Song slides";
      clear(ui.jumpList);
      for (const slide of state.songSlides) {
        const button = make("button", "jump-item");
        button.type = "button";
        if (slide.index === state.slideIndex) button.classList.add("live");
        button.appendChild(
          make(
            "span",
            "jump-label",
            slide.section || `Slide ${Number(slide.index) + 1}`,
          ),
        );
        button.appendChild(make("span", "jump-text", slide.text || ""));
        button.addEventListener("click", () => {
          command("jumpSongSlide", {
            songId: state.songId,
            title: state.title,
            artist: state.subtitle,
            key: state.key,
            slideIndex: slide.index,
          });
          hideSheet("jump");
        });
        ui.jumpList.appendChild(button);
      }
      showSheet("jump");
      return;
    }

    if (
      state.contentType === "scripture" &&
      state.book &&
      state.chapter > 0
    ) {
      loadChapter(state.book, state.chapter, state.subtitle, true);
      return;
    }

    ui.jumpTitle.textContent = "Nothing to jump to";
    clear(ui.jumpList);
    ui.jumpList.appendChild(
      make("div", "search-state", "The live item has no slides or verses."),
    );
    showSheet("jump");
  }

  function openMessage() {
    ui.messageInput.value = state?.stageMessage || "";
    showSheet("message");
    window.setTimeout(() => ui.messageInput.focus(), 100);
  }

  function sendMessage() {
    command("stageMessage", { text: ui.messageInput.value.trim() });
    hideSheet("message");
  }

  function clearMessage() {
    command("stageMessage", { text: "" });
    hideSheet("message");
  }

  function unpair() {
    token = "";
    paired = false;
    state = null;
    songDetail = null;
    chapterDetail = null;
    jumpPending = false;
    localStorage.removeItem(TOKEN_KEY);
    hideAllSheets();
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

  // ── Events ─────────────────────────────────────────────────────────────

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

  ui.prevButton.addEventListener("click", () => command("prev"));
  ui.nextButton.addEventListener("click", () => command("next"));
  ui.blackButton.addEventListener("click", () => command("black"));
  ui.clearButton.addEventListener("click", () => command("clear"));
  ui.liveButton.addEventListener("click", () => command("live"));
  ui.jumpButton.addEventListener("click", openJump);
  ui.messageButton.addEventListener("click", openMessage);
  ui.splashButton.addEventListener("click", () => command("splash"));
  ui.remoteMessageClear.addEventListener("click", () => command("stageMessage", { text: "" }));

  for (const tab of tabs) {
    tab.addEventListener("click", () => setRemotePane(tab.dataset.pane));
  }

  ui.songSearch.addEventListener("input", songSearchChanged);
  ui.songSearch.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      window.clearTimeout(songSearchTimer);
      runSongSearch();
    }
  });
  ui.songBack.addEventListener("click", showSongResults);
  ui.songProject.addEventListener("click", () => {
    if (songDetail) {
      command("selectSong", {
        songId: songDetail.id,
        title: songDetail.title,
        artist: songDetail.artist,
        key: songDetail.key,
      });
    }
  });

  ui.bibleSearch.addEventListener("input", bibleSearchChanged);
  ui.bibleSearch.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      window.clearTimeout(bibleSearchTimer);
      runBibleSearch();
    }
  });
  ui.bibleBack.addEventListener("click", showBibleResults);
  ui.bibleCurrentChapter.addEventListener("click", () => {
    if (state?.book && state?.chapter) {
      loadChapter(state.book, state.chapter, state.subtitle);
    }
  });

  ui.planPrev.addEventListener("click", () => {
    command("prevCue");
    window.setTimeout(loadPlan, 650);
  });
  ui.planNext.addEventListener("click", () => {
    command("nextCue");
    window.setTimeout(loadPlan, 650);
  });

  ui.jumpClose.addEventListener("click", () => hideSheet("jump"));
  ui.messageClose.addEventListener("click", () => hideSheet("message"));
  ui.messageSend.addEventListener("click", sendMessage);
  ui.messageClear.addEventListener("click", clearMessage);
  ui.messageInput.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      sendMessage();
    }
  });
  for (const closer of document.querySelectorAll("[data-close]")) {
    closer.addEventListener("click", () => hideSheet(closer.dataset.close));
  }
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") hideAllSheets();
  });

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
  setRemotePane("now");
  updateClock();
  window.setInterval(updateClock, 30000);
  if (token) {
    ui.connectionLabel.textContent = "Connecting…";
  }
  connect();
})();
