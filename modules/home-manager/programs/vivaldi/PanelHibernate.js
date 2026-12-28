// ==UserScript==
// @name         Panel Hibernate
// @description  Unloads web panels that have been hidden for a while; Memory Saver only covers tabs.
// ==/UserScript==

(() => {
  "use strict";

  const IDLE_MINUTES = 15;
  const CHECK_SECONDS = 60;

  const lastVisible = new Map();

  // Runs in the panel's page: a discard would lose text typed but not sent.
  const hasDraft = () =>
    [...document.querySelectorAll("textarea")].some((el) => el.value !== el.defaultValue) ||
    [...document.querySelectorAll('[contenteditable]:not([contenteditable="false"])')].some((el) => el.textContent.trim());

  async function hibernate(tabId) {
    const tab = await chrome.tabs.get(tabId);
    if (tab.discarded || tab.audible || !/^https?:/.test(tab.url)) return;
    const frames = await chrome.scripting.executeScript({ target: { tabId, allFrames: true }, func: hasDraft });
    if (frames.some((frame) => frame.result)) return;
    await chrome.tabs.discard(tabId);
  }

  function check() {
    const now = Date.now();
    const present = new Set();
    for (const webview of document.querySelectorAll(".webpanel webview[tab_id]")) {
      const tabId = Number(webview.getAttribute("tab_id"));
      present.add(tabId);
      if (webview.closest(".webpanel.visible") || !lastVisible.has(tabId)) lastVisible.set(tabId, now);
      else if (now - lastVisible.get(tabId) >= IDLE_MINUTES * 60_000) {
        hibernate(tabId).catch((error) => console.warn("[PanelHibernate]", tabId, error.message));
      }
    }
    for (const tabId of lastVisible.keys()) if (!present.has(tabId)) lastVisible.delete(tabId);
  }

  setInterval(check, CHECK_SECONDS * 1000);
})();
