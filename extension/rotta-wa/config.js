// Runs before WA-JS loads. No analytics, no "WA-JS" signature, no status sync:
// the extension only creates the driver's group.
window.WPPConfig = {
  deviceName: false,
  disableGoogleAnalytics: true,
  googleAnalyticsId: null,
  poweredBy: null,
  sendStatusToDevice: false,
  syncAllStatus: false,
  linkPreviewApiServers: null,
};
