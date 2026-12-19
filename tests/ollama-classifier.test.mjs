import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { realpathSync, readFileSync } from "node:fs";
import { createServer } from "node:http";
import { dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import test from "node:test";

// Run against the installed Pi loader, including its extension import aliases.
const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const piDir = process.env.PI_PACKAGE_DIR ?? resolve(dirname(realpathSync(
  execFileSync("which", ["pi"], { encoding: "utf8" }).trim(),
)), "../..");
const { loadExtensions } = await import(pathToFileURL(`${piDir}/dist/core/extensions/loader.js`));
const { composeModelProvider } = await import(pathToFileURL(`${piDir}/dist/core/provider-composer.js`));
const { ModelConfig } = await import(pathToFileURL(`${piDir}/dist/core/model-config.js`));
const extensionPath = resolve(root, "private_dot_config/pi/agent/extensions/ollama-classifier.ts");

async function provider() {
  const loaded = await loadExtensions([extensionPath], root);
  assert.deepEqual(loaded.errors, [], "extension must load in Pi");
  const registration = loaded.runtime.pendingProviderRegistrations.find((item) => item.name === "ollama");
  assert.ok(registration, "Ollama classifier provider must be registered");
  return composeModelProvider("ollama", undefined, await ModelConfig.load(undefined), registration.config);
}

test("registers Clef Flash as a local, zero-cost classifier, not a chat model", async () => {
  const p = await provider();
  assert.deepEqual(p.getModels(), [], "classifier must not appear in the chat picker");
  const models = p.getAllModels();
  assert.equal(models.length, 1);
  assert.equal(models[0].type, "classifier");
  assert.equal(models[0].id, "clef-flash:latest");
  assert.equal(models[0].api, "typesafe-system-one");
  assert.equal(models[0].baseUrl, "http://127.0.0.1:11434/v1");
  assert.equal(models[0].contextWindow, 262144);
  assert.deepEqual(models[0].input, ["text"]);
  assert.deepEqual(models[0].cost, { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 });
});

test("delegates bool conversion, usage, and errors to Pi's System One adapter", async (t) => {
  const p = await provider();
  let fail = false;
  const server = createServer(async (req, res) => {
    let body = "";
    for await (const chunk of req) body += chunk;
    assert.equal(req.url, "/v1/systemone");
    const payload = JSON.parse(body);
    assert.equal(payload.model, "clef-flash:latest");
    assert.equal(payload.questions.approved.type, "noul");
    res.writeHead(fail ? 500 : 200, { "Content-Type": "application/json" });
    res.end(JSON.stringify(fail ? { error: "test failure" } : {
      answers: { approved: { type: "noul", noul: 0.95 } },
      usage: { input_tokens: 20, output_tokens: 1 },
    }));
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  t.after(() => new Promise((done) => server.close(done)));
  const model = { ...p.getAllModels()[0], baseUrl: `http://127.0.0.1:${server.address().port}/v1` };
  const context = {
    state: { message: "Looks good" },
    questions: { approved: { type: "bool", instructions: "Is this approval?", criteria: { true: "Approval", false: "Rejection" } } },
  };
  const result = await p.classify(model, context, { apiKey: "ollama" });
  assert.equal(result.stopReason, "stop", result.errorMessage);
  assert.deepEqual(result.answers.approved, { type: "bool", probability: 0.95 });
  assert.equal(result.usage.input, 20);
  assert.equal(result.usage.cost.total, 0);
  fail = true;
  const error = await p.classify(model, context, { apiKey: "ollama" });
  assert.equal(error.stopReason, "error");
  assert.ok(error.errorMessage);
});

test("managed config does not re-add Clef Flash as a chat model and links the extension", () => {
  const config = readFileSync(resolve(root, "private_dot_config/pi/models.json.tmpl"), "utf8");
  assert.ok(!config.includes('"id": "clef-flash:latest"'));
  const links = readFileSync(resolve(root, ".chezmoiscripts/run_after_link-pi-agent-xdg.sh.tmpl"), "utf8");
  assert.ok(links.includes('ensure_link "$legacy/extensions/ollama-classifier.ts" "$config_home/pi/agent/extensions/ollama-classifier.ts"'));
});
