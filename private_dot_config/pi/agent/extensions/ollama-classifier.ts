import { builtinProviders } from "@earendil-works/pi-ai/providers/all";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  // Use Pi's bundled System One implementation: it handles bool/noul conversion,
  // probabilities, usage, cancellation, and errors. The supplied model's baseUrl
  // routes requests to Ollama, not TypeSafe's hosted service.
  const classify = builtinProviders().find((provider) => provider.id === "typesafe")?.classify;
  if (!classify) throw new Error("This Pi version has no System One classifier implementation");

  pi.registerProvider("ollama", {
    baseUrl: "http://127.0.0.1:11434/v1",
    apiKey: "ollama",
    models: [
      {
        type: "classifier",
        id: "clef-flash:latest",
        name: "Clef Flash (Local)",
        api: "typesafe-system-one",
        input: ["text"],
        contextWindow: 262144,
        cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
      },
    ],
    classifiers: {
      "typesafe-system-one": { classify },
    },
  });
}
