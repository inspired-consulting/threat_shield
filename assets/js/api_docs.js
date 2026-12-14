// The page /api/docs. Scalar shows the OpenAPI document of the REST API.
// This file is a bundle of its own, because Scalar is large.

// The browser build has no chunks to load later. It defines `window.Scalar`.
import "../node_modules/@scalar/api-reference/dist/browser/standalone.js";

const element = document.getElementById("api-docs");

window.Scalar.createApiReference(element, {
  url: element.dataset.url,
  defaultHttpClient: { targetKey: "shell", clientKey: "httpie" },
  defaultOpenAllTags: true,
  // Scalar must not store the API token in the browser.
  persistAuth: false,
  // No online services of Scalar. The Content-Security-Policy of the page blocks them, too.
  agent: { disabled: true },
  mcp: { disabled: true },
  telemetry: false,
  hideClientButton: true,
  showDeveloperTools: "never",
});
