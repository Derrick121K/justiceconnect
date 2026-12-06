"use strict";

function isDesktopNavigation(value, trustedOrigin) {
  try {
    const url = new URL(value);
    return Boolean(trustedOrigin) && url.origin === trustedOrigin && !url.username && !url.password &&
      (url.pathname === "/desktop" || url.pathname.startsWith("/desktop/") ||
       (url.pathname === "/login" && url.searchParams.get("desktop") === "1"));
  } catch {
    return false;
  }
}

module.exports = { isDesktopNavigation };
