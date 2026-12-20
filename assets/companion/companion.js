(() => {
  "use strict";

  const TOKEN_KEY = "chancel.companion.token";
  const MODE_KEY = "chancel.companion.mode";
  const PANE_KEY = "chancel.companion.pane";
  const TRANSLATION_KEY = "chancel.companion.translation";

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
    modeButton: el("mode-button"),
    appMenuButton: el("app-menu-button"),
    stageView: el("stage-view"),
    remoteView: el("remote-view"),
    stageSection: el("stage-section"),
    stageClock: el("stage-clock"),
    stageStatus: el("stage-status"),
    stageMessage: el("stage-message"),
    stageLines: el("stage-lines"),
    stageNext: el("stage-next"),
    stageNextLabel: el("stage-next-label"),
    stageNextLines: el("stage-next-lines"),
    stageTitle: el("stage-title"),
    stageSubtitle: el("stage-subtitle"),
    stageKey: el("stage-key"),
    nowStrip: el("now-strip"),
    nowDot: el("now-dot"),
    nowTitle: el("now-title"),
    nowSub: el("now-sub"),
    nowState: el("now-state"),
    nowSheet: el("now-sheet"),
    nowSheetEyebrow: el("now-sheet-eyebrow"),
    nowSheetTitle: el("now-sheet-title"),
    nowSheetMeta: el("now-sheet-meta"),
    nowLines: el("now-lines"),
    nowFooter: el("now-footer"),
    nowNext: el("now-next"),
    nowNextLabel: el("now-next-label"),
    nowNextLines: el("now-next-lines"),
    nowAlert: el("now-alert"),
    nowAlertText: el("now-alert-text"),
    nowAlertDismiss: el("now-alert-dismiss"),
    nowSlides: el("now-slides"),
    nowVideo: el("now-video"),
    nowVideoLabel: el("now-video-label"),
    nowVideoPlay: el("now-video-play"),
    nowVideoPause: el("now-video-pause"),
    nowVideoRestart: el("now-video-restart"),
    undoButton: el("undo-button"),
    undoButtonLabel: el("undo-button-label"),
    nowRecent: el("now-recent"),
    nowRecentItems: el("now-recent-items"),
    nowMessage: el("now-message"),
    nowMessageText: el("now-message-text"),
    nowMessageClear: el("now-message-clear"),
    prevButton: el("prev-button"),
    nextButton: el("next-button"),
    blackButton: el("black-button"),
    clearButton: el("clear-button"),
    liveButton: el("live-button"),
    jumpButton: el("jump-button"),
    messageButton: el("message-button"),
    splashButton: el("splash-button"),
    nextCue: el("next-cue"),
    tabs: Array.from(document.querySelectorAll("[data-pane]")),
    panes: {
      bible: el("pane-bible"),
      songs: el("pane-songs"),
      deck: el("pane-deck"),
      media: el("pane-media"),
      plan: el("pane-plan"),
    },
    songSearch: el("song-search"),
    songSearchClear: el("song-search-clear"),
    songRecent: el("song-recent"),
    songFilters: el("song-filters"),
    songList: el("song-list"),
    songSentinel: el("song-sentinel"),
    songState: el("song-state"),
    songCount: el("song-count"),
    songSheet: el("song-sheet"),
    songDetailTitle: el("song-detail-title"),
    songDetailMeta: el("song-detail-meta"),
    songProject: el("song-project"),
    songSlides: el("song-slides"),
    deckTabs: el("deck-tabs"),
    deckBody: el("deck-body"),
    deckState: el("deck-state"),
    mediaTabs: el("media-tabs"),
    mediaGrid: el("media-grid"),
    mediaSentinel: el("media-sentinel"),
    mediaState: el("media-state"),
    mediaCount: el("media-count"),
    mediaLive: el("media-live"),
    mediaLiveLabel: el("media-live-label"),
    videoPlay: el("video-play"),
    videoPause: el("video-pause"),
    videoRestart: el("video-restart"),
    translationButton: el("translation-button"),
    translationCode: el("translation-code"),
    bibleVersionLabel: el("bible-version-label"),
    translationList: el("translation-list"),
    bibleSearch: el("bible-search"),
    bibleSearchClear: el("bible-search-clear"),
    bibleBrowse: el("bible-browse"),
    bibleSearchState: el("bible-search-state"),
    bibleResults: el("bible-results"),
    bibleLiveButton: el("bible-live-button"),
    bibleLiveRef: el("bible-live-ref"),
    bibleBrowser: el("bible-browser"),
    browserBack: el("browser-back"),
    browserTitle: el("browser-title"),
    browserGrid: el("browser-grid"),
    bibleChapter: el("bible-chapter"),
    chapterBack: el("chapter-back"),
    bibleChapterTitle: el("bible-chapter-title"),
    bibleChapterMeta: el("bible-chapter-meta"),
    bibleVerses: el("bible-verses"),
    versePrev: el("verse-prev"),
    verseNext: el("verse-next"),
    verseLive: el("verse-live"),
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
    menuSheet: el("menu-sheet"),
    menuStage: el("menu-stage"),
    menuRemote: el("menu-remote"),
    unpairButton: el("unpair-button"),
    toast: el("toast"),
  };

  let socket = null;
  let token = localStorage.getItem(TOKEN_KEY) || "";
  let mode = localStorage.getItem(MODE_KEY) === "stage" ? "stage" : "remote";
  let state = null;
  let paired = false;
  let reconnectTimer = null;
  let reconnectDelay = 1000;
  let pairTimeout = null;
  let countdownTimer = null;
  let wakeLock = null;
  let failedConnects = 0;
  let requestSeq = 0;
  let toastTimer = null;

  const app = {
    pane: localStorage.getItem(PANE_KEY) || "songs",
    songFilter: "all",
    songQuery: "",
    songs: [],
    songTotal: 0,
    songOffset: 0,
    songLoading: false,
    songEnded: false,
    libraryRequest: 0,
    searchRequest: 0,
    searchTimer: null,
    songDetail: null,
    songRequest: 0,
    deckTab: "splash",
    deck: null,
    deckLoaded: false,
    deckRequest: 0,
    mediaType: "photo",
    media: [],
    mediaTotal: 0,
    mediaOffset: 0,
    mediaLoading: false,
    mediaEnded: false,
    mediaRequest: 0,
    translations: [],
    books: [],
    translation: "",
    bibleQuery: "",
    bibleResults: [],
    scrollToLive: false,
    bibleRequest: 0,
    bibleTimer: null,
    chapter: null,
    browserMode: "books",
    browserBook: null,
    browserReturnToChapter: false,
    plan: null,
    planRequest: 0,
    planSignature: "",
    planTimer: null,
    alertStyle: "amber",
    jumpPending: false,
    liveSignature: "",
    deckSignature: "",
  };

  const paneObservers = new Map();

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

  function iconUse(name) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("class", "icon");
    svg.setAttribute("aria-hidden", "true");
    const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
    use.setAttribute("href", `#${name}`);
    svg.appendChild(use);
    return svg;
  }

  function clear(node) {
    if (node) node.replaceChildren();
  }

  function showToast(message) {
    if (!message) return;
    ui.toast.textContent = message;
    ui.toast.classList.remove("hidden");
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => {
      ui.toast.classList.add("hidden");
    }, 2200);
  }

  function statusInfo() {
    if (!state) return { label: "STANDBY", key: "standby" };
    if (state.isBlack) return { label: "BLACK", key: "black" };
    if (state.isClear) return { label: "CLEAR", key: "clear" };
    if (state.isLive) return { label: "ON AIR", key: "live" };
    return { label: "STANDBY", key: "standby" };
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

  function nowTitle() {
    if (!state) return "Ready";
    if (state.isBlack) return "Screen is black";
    if (state.isClear) return "Screen is clear";
    if (state.contentType === "photo" || state.contentType === "video") {
      return state.mediaLabel || (state.contentType === "video" ? "Video" : "Photo");
    }
    return state.title || labelFor(state.contentType);
  }

  function nowSubtitle() {
    if (!state) return "Nothing is live yet";
    if (state.isBlack || state.isClear) return "Tap for live controls";
    const parts = [];
    if (state.contentType === "song") {
      if (state.subtitle) parts.push(state.subtitle);
      if (state.totalSlides > 1) {
        parts.push(`Slide ${state.slideIndex + 1} of ${state.totalSlides}`);
      }
    } else if (state.contentType === "scripture") {
      if (state.subtitle) parts.push(state.subtitle);
    } else if (state.contentType === "countdown") {
      const remaining = countdownSeconds();
      parts.push(
        remaining > 0
          ? `${formatCountdown(remaining)} remaining`
          : state.countdownEndMessage || "Countdown finished",
      );
    } else if (state.contentType === "splash") {
      parts.push(state.subtitle || "Welcome screen");
    } else if (state.contentType === "photo" || state.contentType === "video") {
      parts.push(labelFor(state.contentType));
    } else if (state.subtitle) {
      parts.push(state.subtitle);
    }
    if (state.activeAlert && state.activeAlert.text) {
      parts.push(`Alert: ${state.activeAlert.text}`);
    }
    return parts.join(" • ") || "Nothing is live yet";
  }

  function renderNowStrip() {
    const status = statusInfo();
    ui.nowTitle.textContent = nowTitle();
    ui.nowSub.textContent = nowSubtitle();
    ui.nowState.textContent = status.label;
    ui.nowStrip.classList.toggle("is-live", status.key === "live");
    ui.nowStrip.classList.toggle("is-black", status.key === "black");
    ui.nowStrip.classList.toggle("is-clear", status.key === "clear");
  }

  function renderNowSheet() {
    if (ui.nowSheet.classList.contains("hidden")) return;
    const status = statusInfo();
    ui.nowSheetEyebrow.textContent =
      status.key === "live" ? "ON AIR" : status.label;
    ui.nowSheetTitle.textContent = nowTitle();
    ui.nowSheetMeta.textContent = nowSubtitle();
    ui.nowMessage.classList.toggle("hidden", !state?.stageMessage);
    ui.nowMessageText.textContent = state?.stageMessage || "";
    const activeAlert = state?.activeAlert;
    const showAlert = Boolean(activeAlert && activeAlert.text);
    ui.nowAlert.classList.toggle("hidden", !showAlert);
    if (showAlert) ui.nowAlertText.textContent = activeAlert.text;
    const nextLines = state?.nextLines || [];
    const showNext = Boolean(nextLines.length);
    ui.nowNext.classList.toggle("hidden", !showNext);
    if (showNext) {
      ui.nowNextLabel.textContent = state.nextSection
        ? `NEXT · ${state.nextSection}`
        : "NEXT";
      renderRows(ui.nowNextLines, nextLines);
    } else {
      ui.nowNextLines.replaceChildren();
    }
    const isVideoLive = state?.contentType === "video" && state?.videoId;
    ui.nowVideo.classList.toggle("hidden", !isVideoLive);
    if (isVideoLive) {
      ui.nowVideoLabel.textContent = `${
        state.videoPlaying ? "Playing" : "Paused"
      } · ${state.mediaLabel || "Video"}`;
    }
    const canUndo = Boolean(state?.canUndoAir);
    ui.undoButton.classList.toggle("hidden", !canUndo);
    if (canUndo) {
      ui.undoButtonLabel.textContent = `Back to ${
        state.undoAirLabel || "the previous item"
      }`;
    }
    const recentAir = state?.recentAir || [];
    const showRecentAir = Boolean(canUndo && recentAir.length > 1);
    ui.nowRecent.classList.toggle("hidden", !showRecentAir);
    clear(ui.nowRecentItems);
    if (showRecentAir) {
      for (const entry of recentAir) {
        const item = make("button", "recent-air-item");
        item.type = "button";
        const copy = make("span", "recent-air-copy");
        copy.appendChild(
          make("span", "recent-air-label", entry.label || "Previous item"),
        );
        if (entry.detail) {
          copy.appendChild(make("span", "recent-air-detail", entry.detail));
        }
        item.appendChild(copy);
        item.appendChild(iconUse("i-undo"));
        item.addEventListener("click", () => {
          command("restoreAir", { steps: entry.steps });
          showToast(`Back to ${entry.label || "the previous item"}`);
        });
        ui.nowRecentItems.appendChild(item);
      }
    }
    remoteFooterUpdate();
    if (state?.contentType === "countdown") {
      updateCountdown();
    } else if (
      (state?.contentType === "photo" || state?.contentType === "video") &&
      (state.photoId || state.videoId)
    ) {
      renderNowMedia();
    } else {
      renderRows(ui.nowLines, visibleRows());
    }
    renderNowSlides();
    ui.blackButton.classList.toggle("active", Boolean(state?.isBlack));
    ui.clearButton.classList.toggle("active", Boolean(state?.isClear));
    ui.liveButton.classList.toggle("active", Boolean(state?.isLive));
    ui.liveButton.textContent = state?.isLive ? "On Air" : "Go Live";
    const canAdvance =
      state?.contentType === "song" || state?.contentType === "scripture";
    ui.prevButton.disabled = !canAdvance;
    ui.nextButton.disabled = !canAdvance;
    if (state?.nextCueTitle) {
      ui.nextCue.classList.remove("hidden");
      clear(ui.nextCue);
      ui.nextCue.append(
        make("span", "", "NEXT: "),
        make("strong", "", state.nextCueTitle),
      );
    } else {
      ui.nextCue.classList.add("hidden");
    }
  }

  function renderNowSlides() {
    const slides =
      state?.contentType === "song" ? state.songSlides || [] : [];
    const show = slides.length > 1;
    ui.nowSlides.classList.toggle("hidden", !show);
    clear(ui.nowSlides);
    if (!show) return;
    for (const slide of slides) {
      const number = Number(slide.index) + 1;
      const active = slide.index === state.slideIndex;
      const chip = make(
        "button",
        `slide-chip${active ? " is-live" : ""}`,
        String(number),
      );
      chip.type = "button";
      const section = slide.section || `Slide ${number}`;
      const label = `Slide ${number}: ${section}${active ? ", live" : ""}`;
      chip.title = `Slide ${number}: ${section}`;
      chip.setAttribute("aria-label", label);
      if (active) chip.setAttribute("aria-current", "true");
      chip.addEventListener("click", () => {
        command("jumpSongSlide", {
          songId: state.songId,
          title: state.title,
          artist: state.subtitle,
          key: state.key,
          slideIndex: slide.index,
        });
      });
      ui.nowSlides.appendChild(chip);
    }
    const activeChip = ui.nowSlides.querySelector(".is-live");
    if (activeChip && activeChip.scrollIntoView) {
      activeChip.scrollIntoView({
        block: "nearest",
        inline: "center",
        behavior: "smooth",
      });
    }
  }

  function renderNowMedia() {
    const isVideo = state.contentType === "video";
    const id = isVideo ? state.videoId : state.photoId;
    clear(ui.nowLines);
    const img = document.createElement("img");
    img.className = "now-image";
    img.alt = state.mediaLabel || (isVideo ? "Video" : "Photo");
    const route = isVideo ? "thumb" : "photo";
    img.src = `/media/${route}?id=${encodeURIComponent(id)}&t=${encodeURIComponent(token)}`;
    img.addEventListener("error", () => {
      img.remove();
      ui.nowLines.appendChild(
        make("div", "now-footer", state.mediaLabel || "Media"),
      );
    });
    ui.nowLines.appendChild(img);
  }

  function remoteFooterUpdate() {
    if (
      !state ||
      state.contentType === "countdown" ||
      state.contentType === "photo" ||
      state.contentType === "video"
    ) {
      ui.nowFooter.textContent = "";
      return;
    }
    const parts = [];
    if (state?.title) parts.push(state.title);
    if (state?.subtitle) parts.push(state.subtitle);
    if (state?.key) parts.push(`Key ${state.key}`);
    if (state?.totalSlides > 1) {
      parts.push(`${state.slideIndex + 1} / ${state.totalSlides}`);
    }
    ui.nowFooter.textContent = parts.join(" • ");
  }

  // ── Pairing and socket ────────────────────────────────────────────────

  function showPairing(message = "") {
    paired = false;
    stopCountdown();
    renderNowStrip();
    ui.companionScreen.classList.add("hidden");
    ui.pairScreen.classList.remove("hidden");
    ui.disconnected.classList.add("hidden");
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
    setMode(mode, false);
    setPane(app.pane);
    renderNowStrip();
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
        break;
      case "pairRequired":
        token = "";
        localStorage.removeItem(TOKEN_KEY);
        state = null;
        hideAllSheets();
        showPairing("Pairing expired. Enter the code again.");
        break;
      case "state":
        state = message.state;
        render();
        break;
      case "searchSongsResult":
        if (message.requestId === app.searchRequest) {
          renderSongSearchResults(message.results, message.fuzzy === true);
        }
        break;
      case "libraryResult":
        if (
          message.requestId === app.libraryRequest &&
          message.filter === app.songFilter &&
          !app.songQuery
        ) {
          appendSongLibrary(message);
        }
        break;
      case "songResult":
        if (message.requestId === app.songRequest) {
          renderSongDetail(message.song);
        }
        break;
      case "deckResult":
        if (message.requestId === app.deckRequest) {
          app.deck = message;
          app.deckLoaded = true;
          renderDeck();
        }
        break;
      case "mediaResult":
        if (
          message.requestId === app.mediaRequest &&
          message.mediaType === app.mediaType
        ) {
          appendMedia(message);
        }
        break;
      case "scriptureMetaResult":
        app.translations = message.translations || [];
        app.books = message.books || [];
        if (!app.translation) {
          let saved = "";
          try {
            saved = sessionStorage.getItem(TRANSLATION_KEY) || "";
          } catch {
            // Session storage can be unavailable in private modes.
          }
          const codes = app.translations.map((entry) => entry.code);
          app.translation = codes.includes(saved)
            ? saved
            : message.current || "KJV";
        }
        updateTranslationLabels();
        renderTranslationList();
        if (
          !ui.bibleBrowser.classList.contains("hidden") &&
          app.browserMode === "books"
        ) {
          renderBookGrid();
        }
        break;
      case "bibleSearchResult":
        if (message.requestId === app.bibleRequest) {
          app.bibleResults = message.results || [];
          renderBibleResults();
        }
        break;
      case "chapterResult":
        if (message.requestId === app.bibleRequest) {
          if (app.jumpPending) {
            app.jumpPending = false;
            renderJumpVerses(message);
          } else {
            renderChapter(message);
          }
        }
        break;
      case "planResult":
        if (message.requestId === app.planRequest) {
          app.plan = message.plan;
          renderPlan();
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
          showToast(message.message || "Connection error. Reconnecting…");
        }
        break;
      case "pong":
        break;
      default:
        break;
    }
  }

  // ── Mode and panes ────────────────────────────────────────────────────

  function setMode(nextMode, notifyServer = true) {
    mode = nextMode === "stage" ? "stage" : "remote";
    localStorage.setItem(MODE_KEY, mode);
    const isRemote = mode === "remote";
    ui.stageView.classList.toggle("hidden", isRemote);
    ui.remoteView.classList.toggle("hidden", !isRemote);
    ui.modeButton.setAttribute(
      "aria-label",
      isRemote ? "Open stage screen" : "Back to remote",
    );
    ui.modeButton.title = isRemote ? "Stage screen" : "Remote";
    if (notifyServer && paired) {
      send({ type: "mode", mode });
    }
    if (isRemote) {
      ensurePaneData(app.pane);
      renderNowStrip();
    } else {
      renderStage();
      window.requestAnimationFrame(fitStageText);
    }
  }

  function setPane(pane) {
    if (!ui.panes[pane]) return;
    app.pane = pane;
    localStorage.setItem(PANE_KEY, pane);
    for (const tab of ui.tabs) {
      const active = tab.dataset.pane === pane;
      tab.classList.toggle("is-active", active);
      tab.setAttribute("aria-selected", String(active));
    }
    for (const [key, node] of Object.entries(ui.panes)) {
      node.classList.toggle("hidden", key !== pane);
    }
    ensurePaneData(pane);
    if (pane === "deck" && app.deck) {
      renderDeck();
    }
    if (pane === "plan") {
      loadPlan();
    }
    if (pane === "bible") {
      updateVerseStepper();
      updateBibleLiveButton();
    }
  }

  function ensurePaneData(pane) {
    if (pane === "songs" && app.songs.length === 0 && !app.songLoading) {
      loadSongs(true);
    }
    if (pane === "deck" && !app.deckLoaded) {
      loadDeck();
    }
    if (pane === "media" && app.media.length === 0 && !app.mediaLoading) {
      loadMedia(true);
    }
    if (pane === "bible" && app.books.length === 0) {
      loadScriptureMeta();
    }
    if (pane === "plan" && !app.plan) {
      loadPlan();
    }
  }

  function observeSentinel(pane, sentinel, loadMore) {
    if (paneObservers.has(pane)) {
      paneObservers.get(pane).disconnect();
    }
    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) loadMore();
      },
      { root: ui.panes[pane], rootMargin: "300px" },
    );
    observer.observe(sentinel);
    paneObservers.set(pane, observer);
  }

  function showSheet(name) {
    const sheet = el(`${name}-sheet`);
    if (sheet) sheet.classList.remove("hidden");
  }

  function hideSheet(name) {
    const sheet = el(`${name}-sheet`);
    if (sheet) sheet.classList.add("hidden");
  }

  function isSheetOpen(name) {
    const sheet = el(`${name}-sheet`);
    return Boolean(sheet && !sheet.classList.contains("hidden"));
  }

  /// Toggles a sheet closed on second activation. Returns true when opened.
  function toggleSheet(name) {
    if (isSheetOpen(name)) {
      hideSheet(name);
      return false;
    }
    showSheet(name);
    return true;
  }

  function hideAllSheets() {
    for (const name of ["now", "translation", "song", "jump", "message", "menu"]) {
      hideSheet(name);
    }
  }

  // ── Stage display ─────────────────────────────────────────────────────

  function render() {
    renderStage();
    renderNowStrip();
    renderNowSheet();
    renderRecentSongSearches();
    refreshLiveMarks();
    updateBibleLiveButton();
  }

  function renderStage() {
    if (!state) return;
    const status = statusInfo();
    ui.stageStatus.textContent = status.label;
    ui.stageStatus.className = "status-pill";
    if (status.key === "black") ui.stageStatus.classList.add("black");
    if (status.key === "clear") ui.stageStatus.classList.add("clear");
    if (status.key === "standby") ui.stageStatus.classList.add("standby");

    ui.stageSection.textContent = state.section || labelFor(state.contentType);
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
    ui.stageNextLabel.textContent = state.nextSection
      ? `NEXT · ${state.nextSection}`
      : "NEXT";

    if (state.contentType === "countdown") {
      stopCountdown();
      ui.stageNext.classList.add("hidden");
      ui.stageNextLines.replaceChildren();
      startCountdown();
    } else {
      stopCountdown();
      renderRows(ui.stageLines, visibleRows());
      window.requestAnimationFrame(fitStageText);
      if (state.nextLines && state.nextLines.length > 0) {
        ui.stageNext.classList.remove("hidden");
        renderRows(ui.stageNextLines, state.nextLines);
      } else {
        ui.stageNext.classList.add("hidden");
        ui.stageNextLines.replaceChildren();
      }
    }
  }

  function visibleRows() {
    if (state?.lines && state.lines.length > 0) return state.lines;
    if (state?.contentType === "photo" || state?.contentType === "video") {
      return [{ text: nowTitle(), translation: "", repeat: 1 }];
    }
    if (state?.contentType === "splash") {
      return [{ text: state.title || "Welcome", translation: "", repeat: 1 }];
    }
    return [
      {
        text: state?.title || labelFor(state?.contentType),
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

  function stopCountdown() {
    if (countdownTimer) {
      window.clearInterval(countdownTimer);
      countdownTimer = null;
    }
  }

  function startCountdown() {
    if (state?.contentType !== "countdown") return;
    updateCountdown();
    // A paused clock never changes, so it needs no heartbeat. The state
    // broadcast that resumes it re-enters renderStage -> startCountdown.
    if (state.countdownRunning && !countdownTimer) {
      countdownTimer = window.setInterval(updateCountdown, 1000);
    }
  }

  function countdownSeconds() {
    const target = Number(state?.countdownTargetEpochMs || 0);
    // Match liveRemainingSeconds in Dart: ceil, and only trust the target
    // while the clock is actually running (paused clocks hold a remainder).
    if (state?.countdownRunning && target > 0) {
      return Math.ceil((target - Date.now()) / 1000);
    }
    return Number(state?.countdownRemainingSeconds || 0);
  }

  function formatCountdown(totalSeconds) {
    const safe = Math.max(0, Math.floor(totalSeconds));
    const hours = Math.floor(safe / 3600);
    const minutes = Math.floor((safe % 3600) / 60);
    const seconds = safe % 60;
    const mm = String(minutes).padStart(2, "0");
    const ss = String(seconds).padStart(2, "0");
    return hours > 0 ? `${hours}:${mm}:${ss}` : `${mm}:${ss}`;
  }

  function countdownDisplay() {
    const remaining = countdownSeconds();
    const finished = remaining <= 0;
    const overtime =
      finished && Boolean(state?.countdownCountUp) && remaining < 0;
    // Non-count-up timers hold 00:00 once finished; count-up timers show
    // elapsed time with a +, matching the projector and desktop overlay.
    const shown = overtime ? Math.abs(remaining) : Math.max(0, remaining);
    return {
      remaining,
      finished,
      overtime,
      text: `${overtime ? "+" : ""}${formatCountdown(shown)}`,
    };
  }

  function renderCountdownLines(container, timeText, message) {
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

  function updateCountdown() {
    if (!state || state.contentType !== "countdown") return;
    const display = countdownDisplay();
    const message = display.finished
      ? state.countdownEndMessage || ""
      : state.subtitle || "";
    // Only repaint visible surfaces. Replacing hidden stage/now lyrics every
    // second wasted battery while another pane was open on the phone.
    if (!ui.stageView.classList.contains("hidden")) {
      renderCountdownLines(ui.stageLines, display.text, message);
    }
    if (!ui.nowSheet.classList.contains("hidden")) {
      renderCountdownLines(ui.nowLines, display.text, message);
    }
    renderNowStrip();
    if (!ui.nowSheet.classList.contains("hidden")) {
      ui.nowSheetMeta.textContent = nowSubtitle();
    }
    const clock = ui.deckBody.querySelector("[data-live-clock]");
    if (clock) clock.textContent = display.text;
    if (display.finished && !state.countdownCountUp) stopCountdown();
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

  // ── Live marks across panes ───────────────────────────────────────────

  function refreshLiveMarks() {
    if (!state) return;
    const signature = [
      state.contentType,
      state.songId,
      state.slideIndex,
      state.photoId,
      state.videoId,
      state.videoPlaying ? "1" : "0",
      state.book,
      state.chapter,
      state.verse,
      state.title || "",
      state.contentType === "scripture" ? state.subtitle || "" : "",
      state.splashId || "",
      state.countdownId || "",
      state.activeAlert?.id || "",
      state.countdownRunning ? "1" : "0",
      state.activeCueId || "",
    ].join("|");
    if (signature === app.liveSignature) return;
    app.liveSignature = signature;

    if (app.pane === "deck") {
      const deckSignature = [
        state.contentType,
        state.splashId || "",
        state.countdownId || "",
        state.countdownRunning ? "1" : "0",
        state.activeAlert?.id || "",
        state.isLive ? "1" : "0",
      ].join("|");
      if (deckSignature !== app.deckSignature) {
        app.deckSignature = deckSignature;
        renderDeck();
      }
    }

    for (const row of ui.bibleResults.children) {
      const live =
        state.contentType === "scripture" &&
        row.dataset.reference === (state.title || "") &&
        row.dataset.translation === (state.subtitle || "");
      row.classList.toggle("is-live", live);
    }

    for (const tile of ui.mediaGrid.querySelectorAll("[data-media-id]")) {
      const live =
        (state.contentType === "photo" && tile.dataset.mediaId === state.photoId) ||
        (state.contentType === "video" && tile.dataset.mediaId === state.videoId);
      tile.classList.toggle("is-live", live);
    }
    ui.mediaLive.classList.toggle(
      "hidden",
      state.contentType !== "video" || !state.videoId,
    );
    if (state.contentType === "video" && state.videoId) {
      ui.mediaLiveLabel.textContent = `${
        state.videoPlaying ? "Playing" : "Paused"
      } · ${state.mediaLabel || "Video"}`;
    }

    if (app.songDetail && !ui.songSheet.classList.contains("hidden")) {
      renderSongSlides(app.songDetail);
    }
    if (app.chapter && !ui.bibleChapter.classList.contains("hidden")) {
      renderChapter(app.chapter, { fromState: true });
    }
    updateVerseStepper();
    updateBibleLiveButton();
    if (app.plan && app.pane === "plan") {
      const planSig = [state.activeCueId, state.isLive, state.title].join("|");
      if (planSig !== app.planSignature) {
        app.planSignature = planSig;
        window.clearTimeout(app.planTimer);
        app.planTimer = window.setTimeout(loadPlan, 500);
      }
    }
  }

  // ── Songs ─────────────────────────────────────────────────────────────

  function loadSongs(reset) {
    if (!paired || app.songQuery) return;
    if (app.songLoading && !reset) return;
    if (reset) {
      app.songOffset = 0;
      app.songs = [];
      app.songTotal = 0;
      app.songEnded = false;
      clear(ui.songList);
      app.songLoading = false;
    }
    if (app.songEnded) return;
    app.songLoading = true;
    app.libraryRequest = nextRequestId();
    ui.songState.textContent = app.songs.length ? "" : "Loading the library…";
    send({
      type: "getLibrary",
      requestId: app.libraryRequest,
      filter: app.songFilter,
      offset: app.songOffset,
      limit: 40,
    });
    observeSentinel("songs", ui.songSentinel, () => loadSongs(false));
  }

  function appendSongLibrary(message) {
    app.songLoading = false;
    const items = message.items || [];
    app.songs.push(...items);
    app.songOffset = message.offset + items.length;
    app.songTotal = message.total || 0;
    app.songEnded = app.songOffset >= app.songTotal;
    ui.songCount.textContent = `${app.songTotal.toLocaleString()} song${
      app.songTotal === 1 ? "" : "s"
    }`;
    ui.songState.textContent = "";
    for (const song of items) {
      ui.songList.appendChild(songRow(song));
    }
    if (app.songEnded) {
      ui.songState.textContent =
        app.songTotal === 0 ? "No songs on this shelf." : "";
    }
  }

  function songRow(song) {
    const button = make("button", "row");
    button.type = "button";
    if (song.sharedTitle) button.classList.add("is-shared-title");
    const main = make("span", "row-main");
    main.appendChild(make("span", "row-title", song.title));
    if (song.artist) {
      main.appendChild(make("span", "row-artist", song.artist));
    }
    const meta = [
      song.key ? `Key ${song.key}` : "",
      song.uses ? `Sung ${song.uses}×` : "",
    ]
      .filter(Boolean)
      .join(" • ");
    if (meta) main.appendChild(make("span", "row-sub", meta));
    button.appendChild(main);
    const tail = make("span", "row-tail");
    if (song.sections) {
      tail.appendChild(make("span", "count-pill", String(song.sections)));
    }
    tail.appendChild(iconUse("i-chevron"));
    button.appendChild(tail);
    button.addEventListener("click", () => {
      if (app.songQuery) rememberSongSearch(app.songQuery);
      loadSong(song);
    });
    return button;
  }

  function rememberSongSearch(query) {
    const clean = (query || "").trim();
    if (clean.length < 2) return;
    send({ type: "rememberSongSearch", query: clean });
  }

  function renderRecentSongSearches() {
    const queries = state?.recentSongSearches || [];
    const empty = ui.songSearch.value.trim().length === 0;
    const show = empty && queries.length > 0;
    ui.songRecent.classList.toggle("hidden", !show);
    clear(ui.songRecent);
    if (!show) return;
    ui.songRecent.appendChild(
      make("span", "recent-search-label", "Recent"),
    );
    for (const query of queries) {
      const chip = make("button", "chip recent-search-chip", query);
      chip.type = "button";
      chip.addEventListener("click", () => {
        ui.songSearch.value = query;
        runSongSearch(true);
        ui.songSearch.focus();
      });
      ui.songRecent.appendChild(chip);
    }
  }

  function runSongSearch(immediate = false) {
    const query = ui.songSearch.value.trim();
    app.songQuery = query;
    // Bump the request id on every edit so a late reply from an older query
    // cannot overwrite the cleared shelf or a newer query's results.
    app.searchRequest = nextRequestId();
    renderRecentSongSearches();
    ui.songSearchClear.classList.toggle("hidden", !query);
    window.clearTimeout(app.searchTimer);
    if (!query) {
      ui.songFilters.classList.remove("hidden");
      loadSongs(true);
      return;
    }
    ui.songFilters.classList.add("hidden");
    if (query.length < 2) {
      clear(ui.songList);
      ui.songState.textContent = "Keep typing…";
      return;
    }
    const requestId = app.searchRequest;
    const sendSearch = () => {
      app.songLoading = false;
      app.songEnded = true;
      ui.songState.textContent = "Searching…";
      clear(ui.songList);
      send({
        type: "searchSongs",
        requestId,
        query,
      });
    };
    if (immediate) {
      sendSearch();
    } else {
      app.searchTimer = window.setTimeout(sendSearch, 260);
    }
  }

  function renderSongSearchResults(results, fuzzy = false) {
    clear(ui.songList);
    if (!results || results.length === 0) {
      ui.songState.textContent = "No songs found.";
      return;
    }
    ui.songState.textContent = fuzzy
      ? "No exact match. Showing close matches."
      : `${results.length} result${results.length === 1 ? "" : "s"}`;
    for (const song of results) {
      ui.songList.appendChild(songRow(song));
    }
  }

  function loadSong(song) {
    app.songRequest = nextRequestId();
    ui.songDetailTitle.textContent = song.title || "Song";
    ui.songDetailMeta.textContent = [song.artist, song.key ? `Key ${song.key}` : ""]
      .filter(Boolean)
      .join(" • ");
    app.songDetail = null;
    clear(ui.songSlides);
    ui.songSlides.appendChild(
      make("div", "search-state", "Loading slides…"),
    );
    ui.songProject.disabled = true;
    ui.songSheet.classList.remove("hidden");
    send({
      type: "getSong",
      requestId: app.songRequest,
      songId: song.id,
      title: song.title,
      artist: song.artist,
      key: song.key,
    });
  }

  function renderSongDetail(song) {
    if (!song) {
      ui.songSlides.appendChild(
        make("div", "search-state", "That song could not be loaded."),
      );
      return;
    }
    app.songDetail = song;
    ui.songDetailTitle.textContent = song.title || "Song";
    ui.songDetailMeta.textContent = [
      song.artist,
      song.key ? `Key ${song.key}` : "",
      song.slides?.length ? `${song.slides.length} slides` : "",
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
      const live =
        state &&
        state.contentType === "song" &&
        state.songId === song.id &&
        state.slideIndex === slide.index;
      if (live) button.classList.add("live");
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
        showToast(`${slide.section || "Slide"} to the screen`);
        hideSheet("song");
      });
      ui.songSlides.appendChild(button);
    }
    if (!ui.songSlides.children.length) {
      ui.songSlides.appendChild(
        make("div", "search-state", "This song has no slides."),
      );
    }
  }

  // ── Service Deck ──────────────────────────────────────────────────────

  function loadDeck() {
    if (!paired) return;
    app.deckRequest = nextRequestId();
    ui.deckState.textContent = "Loading presets…";
    send({ type: "getDeck", requestId: app.deckRequest });
  }

  function renderDeck() {
    if (!app.deck) return;
    clear(ui.deckBody);
    ui.deckState.textContent = "";
    if (app.deckTab === "splash") renderSplashDeck();
    if (app.deckTab === "countdowns") renderCountdownDeck();
    if (app.deckTab === "alerts") renderAlertDeck();
    if (!ui.deckBody.children.length) {
      ui.deckState.textContent = "Nothing in this deck yet.";
    }
  }

  function renderSplashDeck() {
    for (const splash of app.deck.splash || []) {
      const isLive =
        state?.contentType === "splash" && splash.id === state?.splashId;
      const card = make("div", "card");
      if (isLive) card.classList.add("is-live");
      const top = make("div", "card-top");
      const icon = make("span", "card-icon");
      icon.appendChild(iconUse("i-splash"));
      top.appendChild(icon);
      const copy = make("div", "card-copy");
      copy.appendChild(make("div", "card-title", splash.name || "Welcome"));
      const detail = [splash.templateLabel, splash.tagline]
        .filter(Boolean)
        .join(" • ");
      if (detail) copy.appendChild(make("div", "card-sub", detail));
      top.appendChild(copy);
      if (isLive) top.appendChild(make("span", "card-live", "LIVE"));
      card.appendChild(top);
      const actions = make("div", "card-actions");
      const fire = make(
        "button",
        "action-button",
        isLive ? "Show again" : "Show on screen",
      );
      fire.type = "button";
      fire.addEventListener("click", () => {
        command("fireSplash", { id: splash.id });
        showToast(`${splash.name || "Welcome"} to the screen`);
      });
      actions.appendChild(fire);
      card.appendChild(actions);
      ui.deckBody.appendChild(card);
    }
  }

  function renderCountdownDeck() {
    for (const countdown of app.deck.countdowns || []) {
      const isLive =
        state?.contentType === "countdown" &&
        countdown.id === state?.countdownId;
      const card = make("div", "card");
      if (isLive) card.classList.add("is-live");
      const top = make("div", "card-top");
      const icon = make("span", "card-icon");
      icon.appendChild(iconUse("i-timer"));
      top.appendChild(icon);
      const copy = make("div", "card-copy");
      copy.appendChild(make("div", "card-title", countdown.title || "Countdown"));
      if (countdown.subtitle) {
        copy.appendChild(make("div", "card-sub", countdown.subtitle));
      }
      if (isLive) {
        const clock = make(
          "div",
          "countdown-clock",
          countdownDisplay().text,
        );
        clock.dataset.liveClock = "1";
        copy.appendChild(clock);
      } else {
        copy.appendChild(
          make(
            "div",
            "card-sub",
            `${Math.round(countdown.totalSeconds / 60)} min`,
          ),
        );
      }
      top.appendChild(copy);
      if (isLive) top.appendChild(make("span", "card-live", "LIVE"));
      card.appendChild(top);

      const actions = make("div", "card-actions");
      if (isLive) {
        const minus = make("button", "action-button", "-1m");
        minus.type = "button";
        minus.title = "Subtract 1 minute";
        minus.setAttribute("aria-label", "Subtract 1 minute");
        minus.addEventListener("click", () =>
          command("adjustCountdown", { seconds: -60 }),
        );
        const plus = make("button", "action-button", "+1m");
        plus.type = "button";
        plus.title = "Add 1 minute";
        plus.setAttribute("aria-label", "Add 1 minute");
        plus.addEventListener("click", () =>
          command("adjustCountdown", { seconds: 60 }),
        );
        const toggle = make(
          "button",
          "action-button",
          state?.countdownRunning ? "Pause" : "Resume",
        );
        toggle.type = "button";
        toggle.addEventListener("click", () => command("toggleCountdownPlay"));
        const reset = make("button", "action-button", "Reset");
        reset.type = "button";
        reset.addEventListener("click", () => command("resetCountdown"));
        actions.append(minus, plus, toggle, reset);
      } else {
        const fire = make("button", "action-button", "Start countdown");
        fire.type = "button";
        fire.addEventListener("click", () => {
          command("fireCountdown", { id: countdown.id });
          showToast(`${countdown.title || "Countdown"} is live`);
        });
        actions.appendChild(fire);
      }
      card.appendChild(actions);
      ui.deckBody.appendChild(card);
    }
  }

  function renderAlertDeck() {
    const active = state?.activeAlert;
    if (active) {
      const banner = make("div", "card is-live");
      const top = make("div", "card-top");
      const icon = make("span", "card-icon");
      icon.appendChild(iconUse("i-alert"));
      top.appendChild(icon);
      const copy = make("div", "card-copy");
      copy.appendChild(make("div", "card-title", active.text));
      copy.appendChild(make("div", "card-sub", "Scrolling on the lower third"));
      top.appendChild(copy);
      banner.appendChild(top);
      const actions = make("div", "card-actions");
      const dismiss = make("button", "action-button", "Dismiss");
      dismiss.type = "button";
      dismiss.addEventListener("click", () => command("dismissAlert"));
      actions.appendChild(dismiss);
      banner.appendChild(actions);
      ui.deckBody.appendChild(banner);
    }

    const compose = make("div", "compose");
    const input = make("input", "search-input");
    input.type = "text";
    input.maxLength = 120;
    input.placeholder = "Type an alert";
    input.setAttribute("aria-label", "Alert text");
    input.id = "alert-text";
    compose.appendChild(input);
    const row = make("div", "compose-row");
    const swatches = make("div", "style-swatches");
    const styles = [
      ["amber", "#f59e0b"],
      ["crimson", "#ef4444"],
      ["blue", "#38bdf8"],
      ["green", "#10b981"],
    ];
    for (const [name, color] of styles) {
      const swatch = make("button", "swatch");
      swatch.type = "button";
      swatch.style.setProperty("--swatch", color);
      swatch.setAttribute("aria-label", `${name} alert`);
      swatch.classList.toggle("is-active", app.alertStyle === name);
      swatch.addEventListener("click", () => {
        app.alertStyle = name;
        for (const other of swatches.children) {
          other.classList.toggle("is-active", other === swatch);
        }
      });
      swatches.appendChild(swatch);
    }
    row.appendChild(swatches);
    const quick = make("button", "primary-button", "Send");
    quick.type = "button";
    quick.addEventListener("click", () => {
      const text = input.value.trim();
      if (!text) {
        input.focus();
        return;
      }
      command("quickAlert", { text, style: app.alertStyle });
      input.value = "";
      showToast("Alert sent to the ticker");
    });
    input.addEventListener("keydown", (event) => {
      if (event.key === "Enter") {
        event.preventDefault();
        quick.click();
      }
    });
    row.appendChild(quick);
    compose.appendChild(row);
    ui.deckBody.appendChild(compose);

    for (const alert of app.deck.alerts || []) {
      const card = make("div", "card");
      const isLive = alert.id === state?.activeAlert?.id;
      if (isLive) card.classList.add("is-live");
      const top = make("div", "card-top");
      const icon = make("span", "card-icon");
      icon.appendChild(iconUse("i-alert"));
      top.appendChild(icon);
      const copy = make("div", "card-copy");
      copy.appendChild(make("div", "card-title", alert.text));
      copy.appendChild(make("div", "card-sub", alert.category || "Notice"));
      top.appendChild(copy);
      if (isLive) top.appendChild(make("span", "card-live", "LIVE"));
      card.appendChild(top);
      const actions = make("div", "card-actions");
      const fire = make(
        "button",
        "action-button",
        isLive ? "Show again" : "Send to ticker",
      );
      fire.type = "button";
      fire.addEventListener("click", () => {
        command("fireAlert", { id: alert.id });
        showToast("Alert sent to the ticker");
      });
      actions.appendChild(fire);
      card.appendChild(actions);
      ui.deckBody.appendChild(card);
    }
  }

  // ── Media ─────────────────────────────────────────────────────────────

  function loadMedia(reset) {
    if (!paired) return;
    if (app.mediaLoading && !reset) return;
    if (reset) {
      app.mediaOffset = 0;
      app.media = [];
      app.mediaTotal = 0;
      app.mediaEnded = false;
      clear(ui.mediaGrid);
      app.mediaLoading = false;
    }
    if (app.mediaEnded) return;
    app.mediaLoading = true;
    app.mediaRequest = nextRequestId();
    ui.mediaState.textContent = app.media.length ? "" : "Loading media…";
    send({
      type: "getMedia",
      requestId: app.mediaRequest,
      mediaType: app.mediaType,
      offset: app.mediaOffset,
      limit: 30,
    });
    observeSentinel("media", ui.mediaSentinel, () => loadMedia(false));
  }

  function appendMedia(message) {
    app.mediaLoading = false;
    const items = message.items || [];
    app.media.push(...items);
    app.mediaOffset = message.offset + items.length;
    app.mediaTotal = message.total || 0;
    app.mediaEnded = app.mediaOffset >= app.mediaTotal;
    ui.mediaCount.textContent = `${app.mediaTotal.toLocaleString()} ${
      app.mediaType === "video" ? "video" : "photo"
    }${app.mediaTotal === 1 ? "" : "s"}`;
    ui.mediaState.textContent =
      app.mediaTotal === 0
        ? app.mediaType === "video"
          ? "No videos in the library."
          : "No photos in the library."
        : "";
    for (const item of items) {
      ui.mediaGrid.appendChild(mediaTile(item));
    }
  }

  function mediaTile(item) {
    const tile = make("button", "media-tile");
    tile.type = "button";
    tile.dataset.mediaId = item.id;
    if (
      (state?.contentType === "photo" && state.photoId === item.id) ||
      (state?.contentType === "video" && state.videoId === item.id)
    ) {
      tile.classList.add("is-live");
    }
    const thumb = make("span", "media-thumb");
    if (item.thumb) {
      const img = document.createElement("img");
      img.loading = "lazy";
      img.alt = "";
      const route = app.mediaType === "video" ? "thumb" : "photo";
      img.src = `/media/${route}?id=${encodeURIComponent(item.id)}&t=${encodeURIComponent(token)}`;
      img.addEventListener("error", () => {
        img.remove();
        thumb.appendChild(iconUse("i-media"));
      });
      thumb.appendChild(img);
    } else {
      thumb.appendChild(iconUse("i-media"));
    }
    tile.appendChild(thumb);
    tile.appendChild(make("span", "media-label", item.label || "Media"));
    tile.addEventListener("click", () => {
      if (app.mediaType === "video") {
        command("selectVideo", { id: item.id });
        showToast(`Projecting ${item.label || "video"}`);
      } else {
        command("selectPhoto", { id: item.id });
        showToast(`Projecting ${item.label || "photo"}`);
      }
    });
    return tile;
  }

  // ── Scriptures ────────────────────────────────────────────────────────

  function loadScriptureMeta() {
    if (!paired) return;
    send({ type: "getScriptureMeta", requestId: nextRequestId() });
  }

  function updateTranslationLabels() {
    const code = app.translation || "KJV";
    ui.translationCode.textContent = code;
    const meta = app.translations.find((item) => item.code === code);
    ui.bibleVersionLabel.textContent = meta?.label || code;
  }

  function renderTranslationList() {
    clear(ui.translationList);
    for (const item of app.translations) {
      const button = make("button", "row");
      button.type = "button";
      if (item.code === app.translation) button.classList.add("is-live");
      const main = make("span", "row-main");
      main.appendChild(make("span", "row-title", item.label || item.code));
      main.appendChild(
        make("span", "row-sub", `${item.code} • ${item.kind || ""}`),
      );
      button.appendChild(main);
      const tail = make("span", "row-tail");
      if (item.code === app.translation) {
        const check = make("span", "count-pill");
        check.appendChild(iconUse("i-check"));
        tail.appendChild(check);
      }
      button.appendChild(tail);
      button.addEventListener("click", () => {
        const changed = app.translation !== item.code;
        app.translation = item.code;
        try {
          sessionStorage.setItem(TRANSLATION_KEY, item.code);
        } catch {
          // Session storage can be unavailable in private modes.
        }
        updateTranslationLabels();
        renderTranslationList();
        hideSheet("translation");
        if (!changed) return;

        // Invalidate any reply started in the old translation before deciding
        // what to reload; otherwise a late result overwrites the new view.
        window.clearTimeout(app.bibleTimer);
        app.bibleRequest = nextRequestId();
        const browserVisible = !ui.bibleBrowser.classList.contains("hidden");
        const chapterVisible = !ui.bibleChapter.classList.contains("hidden");
        const query = ui.bibleSearch.value.trim();
        if (chapterVisible && app.chapter) {
          loadChapter(app.chapter.book, app.chapter.chapter, true);
        } else if (!browserVisible && query.length >= 2) {
          runBibleSearch(true);
        } else if (!browserVisible && query.length === 1) {
          runBibleSearch();
        }
      });
      ui.translationList.appendChild(button);
    }
  }

  function runBibleSearch(immediate = false) {
    const query = ui.bibleSearch.value.trim();
    app.bibleQuery = query;
    // Invalidate any chapter or older-search reply before scheduling this
    // query, so a late response can never replace what the operator typed.
    app.bibleRequest = nextRequestId();
    ui.bibleSearchClear.classList.toggle("hidden", !query);
    window.clearTimeout(app.bibleTimer);
    if (!query) {
      ui.bibleSearchState.textContent = "";
      clear(ui.bibleResults);
      showBibleResults();
      return;
    }
    if (query.length < 2) {
      clear(ui.bibleResults);
      ui.bibleSearchState.textContent = "Keep typing…";
      showBibleResults();
      return;
    }
    const requestId = app.bibleRequest;
    const sendSearch = () => {
      showBibleResults();
      clear(ui.bibleResults);
      ui.bibleSearchState.textContent = "Searching…";
      send({
        type: "searchBible",
        requestId,
        query,
        translation: app.translation,
      });
    };
    if (immediate) {
      sendSearch();
    } else {
      app.bibleTimer = window.setTimeout(sendSearch, 260);
    }
  }

  function showBibleResults() {
    ui.bibleBrowser.classList.add("hidden");
    ui.bibleChapter.classList.add("hidden");
    ui.bibleResults.classList.remove("hidden");
    ui.bibleSearchState.classList.remove("hidden");
    app.chapterFromBrowser = false;
  }

  function renderBibleResults() {
    showBibleResults();
    clear(ui.bibleResults);
    if (!app.bibleResults.length) {
      ui.bibleSearchState.textContent = "No verses found.";
      return;
    }
    ui.bibleSearchState.textContent = `${app.bibleResults.length} result${
      app.bibleResults.length === 1 ? "" : "s"
    }`;
    for (const verse of app.bibleResults) {
      const button = make("button", "row");
      button.type = "button";
      button.dataset.reference = verse.reference || "";
      button.dataset.translation = verse.translation || "";
      const isLive =
        state?.contentType === "scripture" &&
        verse.reference === state?.title &&
        state?.subtitle === verse.translation;
      if (isLive) button.classList.add("is-live");
      const main = make("span", "row-main");
      main.appendChild(make("span", "row-title", verse.reference));
      main.appendChild(make("span", "row-sub", verse.text));
      button.appendChild(main);
      if (verse.translation) {
        button.appendChild(make("span", "count-pill", verse.translation));
      }
      button.addEventListener("click", () => {
        command("selectVerse", {
          reference: verse.reference,
          translation: verse.translation || app.translation,
        });
        showToast(`${verse.reference} to the screen`);
      });
      ui.bibleResults.appendChild(button);
    }
  }

  function openBookBrowser() {
    // A pending search or jump lookup must not pull the pane away from the
    // browser after the operator has opened it.
    window.clearTimeout(app.bibleTimer);
    app.jumpPending = false;
    app.bibleRequest = nextRequestId();
    app.browserReturnToChapter = !ui.bibleChapter.classList.contains("hidden");
    app.browserMode = "books";
    app.browserBook = null;
    ui.bibleResults.classList.add("hidden");
    ui.bibleChapter.classList.add("hidden");
    ui.bibleBrowser.classList.remove("hidden");
    ui.bibleSearchState.textContent = "";
    ui.bibleSearchState.classList.add("hidden");
    ui.browserTitle.textContent = "Books";
    ui.browserBack.classList.add("hidden");
    renderBookGrid();
  }

  function closeBookBrowser() {
    ui.bibleBrowser.classList.add("hidden");
    if (app.browserReturnToChapter && app.chapter) {
      // If the translation changed while the book browser covered the
      // chapter, reload it instead of showing the old version's text.
      if (
        app.chapter.translation &&
        app.chapter.translation.toUpperCase() !==
          (app.translation || "").toUpperCase()
      ) {
        loadChapter(app.chapter.book, app.chapter.chapter, true);
        return;
      }
      renderChapter(app.chapter, { fromState: true });
      return;
    }
    showBibleResults();
    const query = ui.bibleSearch.value.trim();
    if (query.length >= 2) {
      runBibleSearch(true);
    } else if (query.length === 1) {
      ui.bibleSearchState.textContent = "Keep typing…";
    }
  }

  function toggleBookBrowser() {
    if (!ui.bibleBrowser.classList.contains("hidden")) {
      closeBookBrowser();
      return;
    }
    openBookBrowser();
  }

  function renderBookGrid() {
    clear(ui.browserGrid);
    ui.browserTitle.textContent = "Books";
    ui.browserBack.classList.add("hidden");
    if (!app.books.length) {
      loadScriptureMeta();
      ui.browserGrid.appendChild(
        make("div", "search-state", "Loading books…"),
      );
      return;
    }
    for (const book of app.books) {
      const button = make("button", "book-button", book.name);
      button.type = "button";
      button.addEventListener("click", () => openChapterGrid(book));
      ui.browserGrid.appendChild(button);
    }
  }

  function openChapterGrid(book) {
    app.browserMode = "chapters";
    app.browserBook = book;
    ui.browserTitle.textContent = book.name;
    ui.browserBack.classList.remove("hidden");
    clear(ui.browserGrid);
    for (let chapter = 1; chapter <= book.chapters; chapter += 1) {
      const button = make("button", "book-button", String(chapter));
      button.type = "button";
      button.addEventListener("click", () => {
        app.chapterFromBrowser = true;
        loadChapter(book.name, chapter, true);
      });
      ui.browserGrid.appendChild(button);
    }
  }

  function liveScripture() {
    if (
      !state ||
      state.contentType !== "scripture" ||
      !state.book ||
      !(state.chapter > 0)
    ) {
      return null;
    }
    return {
      book: state.book,
      chapter: state.chapter,
      reference:
        state.title || `${state.book} ${state.chapter}:${state.verse || 1}`,
    };
  }

  function updateBibleLiveButton() {
    const live = liveScripture();
    const show = Boolean(live);
    ui.bibleLiveButton.classList.toggle("hidden", !show);
    if (show) {
      ui.bibleLiveRef.textContent = live.reference;
    }
  }

  function scrollToLiveVerseItem() {
    const item = ui.bibleVerses.querySelector(".jump-item.live");
    if (item && item.scrollIntoView) {
      item.scrollIntoView({ block: "center", behavior: "smooth" });
    }
  }

  function returnToLiveVerse() {
    const live = liveScripture();
    if (!live) return;
    window.clearTimeout(app.bibleTimer);
    app.chapterFromBrowser = false;
    app.bibleQuery = "";
    ui.bibleSearch.value = "";
    ui.bibleSearchClear.classList.add("hidden");
    ui.bibleSearchState.textContent = "";
    clear(ui.bibleResults);
    app.chapterFromBrowser = false;
    if (
      app.chapter &&
      app.chapter.book === live.book &&
      app.chapter.chapter === live.chapter &&
      !ui.bibleChapter.classList.contains("hidden")
    ) {
      scrollToLiveVerseItem();
      return;
    }
    loadChapter(live.book, live.chapter, true, { scrollToLive: true });
  }

  function loadChapter(
    book,
    chapter,
    showInPane = true,
    { scrollToLive = false } = {},
  ) {
    if (!book || !chapter) return;
    window.clearTimeout(app.bibleTimer);
    app.bibleRequest = nextRequestId();
    app.jumpPending = !showInPane;
    app.scrollToLive = showInPane && scrollToLive;
    if (showInPane) {
      ui.bibleSearchState.classList.remove("hidden");
      ui.bibleSearchState.textContent = "Loading chapter…";
      ui.bibleResults.classList.add("hidden");
      ui.bibleBrowser.classList.add("hidden");
    }
    send({
      type: "getChapter",
      requestId: app.bibleRequest,
      book,
      chapter,
      translation: app.translation,
    });
  }

  function renderChapter(result, { fromState = false } = {}) {
    app.chapter = result;
    ui.bibleSearchState.classList.remove("hidden");
    ui.bibleSearchState.textContent = "";
    ui.bibleBrowser.classList.add("hidden");
    ui.bibleResults.classList.add("hidden");
    ui.bibleChapter.classList.remove("hidden");
    ui.bibleChapterTitle.textContent = `${result.book} ${result.chapter}`;
    ui.bibleChapterMeta.textContent = result.translation || "";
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
        showToast(`${verse.reference} to the screen`);
      });
      ui.bibleVerses.appendChild(button);
    }
    if (!ui.bibleVerses.children.length) {
      ui.bibleVerses.appendChild(
        make("div", "search-state", "No verses in this chapter."),
      );
    }
    const shouldScroll = !fromState && app.scrollToLive;
    if (!fromState) app.scrollToLive = false;
    updateBibleLiveButton();
    if (shouldScroll) {
      window.requestAnimationFrame(scrollToLiveVerseItem);
    }
  }

  function updateVerseStepper() {
    if (state?.contentType === "scripture" && state.title) {
      ui.verseLive.textContent = `${state.title} • ${state.subtitle || ""}`;
    } else {
      ui.verseLive.textContent = "No verse live";
    }
  }

  // ── Plan ──────────────────────────────────────────────────────────────

  function loadPlan() {
    if (!paired) return;
    app.planRequest = nextRequestId();
    ui.planState.textContent = "Loading run sheet…";
    send({ type: "getPlan", requestId: app.planRequest });
  }

  function renderPlan() {
    const plan = app.plan;
    if (!plan) return;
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

      const done = make("button", "plan-done");
      done.type = "button";
      done.setAttribute(
        "aria-label",
        item.isCompleted ? "Mark cue not done" : "Mark cue done",
      );
      if (item.isCompleted) {
        done.classList.add("done");
        done.appendChild(iconUse("i-check"));
      }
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
        showToast(`${item.title || "Cue"} is live`);
        window.setTimeout(loadPlan, 650);
      };
      fireButton.addEventListener("click", fire);
      row.appendChild(fireButton);
      ui.planItems.appendChild(row);
    }
  }

  // ── Jump and message sheets ───────────────────────────────────────────

  function openJump() {
    if (isSheetOpen("jump")) {
      hideSheet("jump");
      return;
    }
    if (app.jumpPending) {
      // A second tap cancels the chapter lookup instead of stacking requests.
      app.jumpPending = false;
      app.bibleRequest = nextRequestId();
      return;
    }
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
      loadChapter(state.book, state.chapter, false);
      return;
    }

    ui.jumpTitle.textContent = "Nothing to jump to";
    clear(ui.jumpList);
    ui.jumpList.appendChild(
      make("div", "search-state", "The live item has no slides or verses."),
    );
    showSheet("jump");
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
    showSheet("jump");
  }

  function openMessage() {
    if (isSheetOpen("message")) {
      hideSheet("message");
      return;
    }
    ui.messageInput.value = state?.stageMessage || "";
    showSheet("message");
    window.setTimeout(() => ui.messageInput.focus(), 100);
  }

  function sendMessage() {
    command("stageMessage", { text: ui.messageInput.value.trim() });
    hideSheet("message");
    showToast("Message sent to the stage");
  }

  function clearMessage() {
    command("stageMessage", { text: "" });
    hideSheet("message");
  }

  function unpair() {
    token = "";
    paired = false;
    state = null;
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

  function updateClock() {
    const now = new Date();
    ui.stageClock.textContent = now.toLocaleTimeString([], {
      hour: "2-digit",
      minute: "2-digit",
    });
  }

  // ── Events ────────────────────────────────────────────────────────────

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

  ui.modeButton.addEventListener("click", () => {
    setMode(mode === "remote" ? "stage" : "remote");
  });
  ui.appMenuButton.addEventListener("click", () => {
    if (!toggleSheet("menu")) return;
    ui.menuStage.classList.toggle("hidden", mode === "stage");
    ui.menuRemote.classList.toggle("hidden", mode === "remote");
  });
  ui.menuStage.addEventListener("click", () => {
    setMode("stage");
    hideSheet("menu");
  });
  ui.menuRemote.addEventListener("click", () => {
    setMode("remote");
    hideSheet("menu");
  });
  ui.unpairButton.addEventListener("click", () => {
    hideSheet("menu");
    unpair();
  });

  ui.nowStrip.addEventListener("click", () => {
    if (!toggleSheet("now")) return;
    renderNowSheet();
  });
  ui.prevButton.addEventListener("click", () => command("prev"));
  ui.nextButton.addEventListener("click", () => command("next"));
  ui.blackButton.addEventListener("click", () => command("black"));
  ui.clearButton.addEventListener("click", () => command("clear"));
  ui.liveButton.addEventListener("click", () => command("live"));
  ui.jumpButton.addEventListener("click", openJump);
  ui.messageButton.addEventListener("click", openMessage);
  ui.splashButton.addEventListener("click", () => command("splash"));
  ui.nowMessageClear.addEventListener("click", () =>
    command("stageMessage", { text: "" }),
  );
  ui.nowAlertDismiss.addEventListener("click", () => command("dismissAlert"));

  for (const tab of ui.tabs) {
    tab.addEventListener("click", () => setPane(tab.dataset.pane));
  }

  for (const chip of ui.songFilters.querySelectorAll("[data-song-filter]")) {
    chip.addEventListener("click", () => {
      if (app.songFilter === chip.dataset.songFilter) return;
      app.songFilter = chip.dataset.songFilter;
      for (const other of ui.songFilters.children) {
        other.classList.toggle("is-active", other === chip);
        other.setAttribute(
          "aria-selected",
          String(other === chip),
        );
      }
      loadSongs(true);
    });
  }

  ui.songSearch.addEventListener("input", () => runSongSearch());
  ui.songSearch.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      runSongSearch(true);
      rememberSongSearch(ui.songSearch.value);
    }
  });
  ui.songSearchClear.addEventListener("click", () => {
    ui.songSearch.value = "";
    runSongSearch();
    ui.songSearch.focus();
  });
  ui.songProject.addEventListener("click", () => {
    if (app.songDetail) {
      command("selectSong", {
        songId: app.songDetail.id,
        title: app.songDetail.title,
        artist: app.songDetail.artist,
        key: app.songDetail.key,
      });
      showToast(`${app.songDetail.title} is live`);
      hideSheet("song");
    }
  });

  for (const tab of ui.deckTabs.querySelectorAll("[data-deck-tab]")) {
    tab.addEventListener("click", () => {
      if (app.deckTab === tab.dataset.deckTab) return;
      app.deckTab = tab.dataset.deckTab;
      for (const other of ui.deckTabs.children) {
        other.classList.toggle("is-active", other === tab);
        other.setAttribute("aria-selected", String(other === tab));
      }
      renderDeck();
    });
  }

  for (const tab of ui.mediaTabs.querySelectorAll("[data-media-tab]")) {
    tab.addEventListener("click", () => {
      if (app.mediaType === tab.dataset.mediaTab) return;
      app.mediaType = tab.dataset.mediaTab;
      for (const other of ui.mediaTabs.children) {
        other.classList.toggle("is-active", other === tab);
        other.setAttribute("aria-selected", String(other === tab));
      }
      loadMedia(true);
    });
  }

  ui.undoButton.addEventListener("click", () => {
    const label = state?.undoAirLabel || "the previous item";
    command("undoAir");
    showToast(`Back to ${label}`);
  });
  ui.videoPlay.addEventListener("click", () => command("videoPlay"));
  ui.videoPause.addEventListener("click", () => command("videoPause"));
  ui.videoRestart.addEventListener("click", () => command("videoRestart"));
  ui.nowVideoPlay.addEventListener("click", () => command("videoPlay"));
  ui.nowVideoPause.addEventListener("click", () => command("videoPause"));
  ui.nowVideoRestart.addEventListener("click", () => command("videoRestart"));

  ui.translationButton.addEventListener("click", () => {
    if (isSheetOpen("translation")) {
      hideSheet("translation");
      return;
    }
    if (!app.translations.length) loadScriptureMeta();
    renderTranslationList();
    showSheet("translation");
  });
  ui.bibleSearch.addEventListener("input", () => runBibleSearch());
  ui.bibleSearch.addEventListener("keydown", (event) => {
    if (event.key === "Enter") {
      event.preventDefault();
      runBibleSearch(true);
    }
  });
  ui.bibleSearchClear.addEventListener("click", () => {
    ui.bibleSearch.value = "";
    runBibleSearch();
    ui.bibleSearch.focus();
  });
  ui.bibleBrowse.addEventListener("click", toggleBookBrowser);
  ui.bibleLiveButton.addEventListener("click", returnToLiveVerse);
  ui.browserBack.addEventListener("click", () => {
    if (app.browserMode === "chapters") {
      renderBookGrid();
    } else {
      showBibleResults();
    }
  });
  ui.chapterBack.addEventListener("click", () => {
    app.chapter = null;
    if (app.chapterFromBrowser && app.browserBook) {
      ui.bibleChapter.classList.add("hidden");
      ui.bibleBrowser.classList.remove("hidden");
      openChapterGrid(app.browserBook);
      return;
    }
    showBibleResults();
  });
  ui.versePrev.addEventListener("click", () => command("prev"));
  ui.verseNext.addEventListener("click", () => command("next"));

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
  setPane(app.pane);
  updateClock();
  window.setInterval(updateClock, 30000);
  if (token) {
    ui.connectionLabel.textContent = "Connecting…";
  }
  connect();
})();
