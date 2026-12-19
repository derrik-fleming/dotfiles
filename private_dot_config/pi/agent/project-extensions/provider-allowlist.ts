import { ModelRuntime, type ExtensionAPI } from "@earendil-works/pi-coding-agent";

// Pi 1.5.2 swallows provider-event errors. Guard its shared request preparation
// instead, before auth or transport dispatch. Recheck this internal API on upgrades.
type RequestRuntime = {
  prepareRequest(model: { provider: string }, options?: unknown): Promise<unknown>;
};

export default function (pi: ExtensionAPI) {
  const prototype = ModelRuntime.prototype as unknown as RequestRuntime;
  let original = prototype.prepareRequest;
  const restoreListings: (() => void)[] = [];

  function isAllowed(model: { provider: string }) {
    const { allowedProviders } = pi.getSettings() as { allowedProviders?: unknown };
    return (
      Array.isArray(allowedProviders) &&
      allowedProviders.every((provider) => typeof provider === "string" && provider.trim() !== "") &&
      allowedProviders.includes(model.provider)
    );
  }

  async function guarded(this: RequestRuntime, model: { provider: string }, options?: unknown) {
    if (!isAllowed(model)) {
      throw new Error(`Provider "${model.provider}" blocked by allowedProviders in Pi settings.`);
    }
    return original.call(this, model, options);
  }

  pi.on("session_start", () => {
    if (prototype.prepareRequest === guarded) return;
    original = prototype.prepareRequest;
    prototype.prepareRequest = guarded;

    // Filter on read, not in the cached catalog: refreshes cannot bring blocked
    // models back, and unloading the extension leaves the catalog untouched.
    const methods = [
      "getModels", "getAllModels", "getModelsOfType", "getAvailableSnapshot",
      "getAvailable", "getAllAvailable", "getAvailableOfType",
    ] as const;
    type ModelList = readonly { provider: string }[];
    type ListMethod = (this: ModelRuntime, ...args: unknown[]) => ModelList | Promise<ModelList>;
    const listings = ModelRuntime.prototype as unknown as Record<typeof methods[number], ListMethod>;
    for (const name of methods) {
      const previous = listings[name];
      const filtered: ListMethod = function (...args) {
        const result = previous.apply(this, args);
        return Array.isArray(result)
          ? result.filter(isAllowed)
          : (result as Promise<ModelList>).then((models) => models.filter(isAllowed));
      };
      listings[name] = filtered;
      restoreListings.push(() => {
        if (listings[name] === filtered) listings[name] = previous;
      });
    }
  });

  pi.on("session_shutdown", () => {
    if (prototype.prepareRequest === guarded) prototype.prepareRequest = original;
    for (const restore of restoreListings.splice(0)) restore();
  });
}
