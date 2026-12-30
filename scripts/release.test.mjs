import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import test from "node:test";

const root = new URL("../", import.meta.url);
const read = file => readFileSync(new URL(file, root), "utf8");

test("the package is independent and contains the existing utilities plus Raid Consumables and Raid Buffs", () => {
  const toc = read("DoctorsTitanExtensions.toc");
  assert.match(toc, /^## SavedVariables: DoctorsTitanExtensionsDB$/m);
  assert.match(toc, /^## SavedVariablesPerCharacter: DoctorsTitanExtensionsCharacterDB$/m);
  assert.match(toc, /^## X-Curse-Project-ID: 1864223$/m);
  assert.match(toc, /^## OptionalDeps: Titan$/m);
  assert.doesNotMatch(toc, /ForeverMacroManager|Dependencies:|RequiredDeps:|LoadOnDemand:/);
  const modules = toc.split(/\r?\n/).filter(line => line && !line.startsWith("#"));
  assert.deepEqual(modules, [
    "Runtime.lua", "ConsumableCatalog.lua", "BandageCatalog.lua", "Bandages.lua", "SmartConsumables.lua", "FoodBuffCatalog.lua",
    "FoodBuffs.lua", "RaidConsumableCatalog.lua", "RaidConsumablePresets.lua", "RaidReagentCatalog.lua", "NativeTooltipColumns.lua",
    "RaidConsumables.lua", "RaidBuffCatalog.lua", "RaidBuffs.lua", "RaidBuffsTooltip.lua",
    "SpecGear.lua", "Settings.lua", "SmartTooltip.lua",
    "SpecGearBroker.lua", "TitanConsumables.lua", "RaidConsumablesBroker.lua", "RaidBuffsBroker.lua", "Changelog.lua",
  ]);
  for (const module of modules) assert.ok(read(module).length);
  assert.deepEqual(readdirSync(root).filter(file => file.endsWith(".lua")).sort(), [...modules].sort());
  assert.match(read(".pkgmeta"), /^package-as: DoctorsTitanExtensions$/m);
  for (const excluded of ["docs", "scripts", "spec", "node_modules", "compatibility.json"]) {
    assert.ok(read(".pkgmeta").includes(`  - ${excluded}`));
  }
  assert.match(read("LICENSE"), /MIT License/);
  assert.equal(JSON.parse(read("package.json")).license, "MIT");
  assert.equal(JSON.parse(read("package-lock.json")).packages[""].license, "MIT");
});

test("Changesets controls versions and the seed cannot publish under any tag", () => {
  const manifest = JSON.parse(read("package.json"));
  assert.equal(manifest.scripts.version, "changeset version && node scripts/build-changelog.mjs");
  const config = JSON.parse(read(".changeset/config.json"));
  assert.deepEqual(config.privatePackages, { version: true, tag: false });
  const workflow = read(".github/workflows/release.yml");
  assert.match(workflow, /uses: changesets\/action@v2/);
  assert.match(workflow, /version-script: npm run version/);
  assert.match(workflow, /\[ "\$package_version" = 0\.0\.0 \]/);
  assert.match(workflow, /\[ "\$version" != "v\$package_version" \]/);
  assert.match(workflow, /CF_API_TOKEN: \$\{\{ secrets.CF_API_TOKEN \}\}/);
  assert.doesNotMatch(workflow, /pull_request:|--approve|pr merge/);
  if (manifest.version === "0.0.0") {
    assert.ok(readdirSync(new URL(".changeset/", root)).some(file =>
      file.endsWith(".md") && file !== "README.md" &&
      /"forever-titan-extensions": minor/.test(read(`.changeset/${file}`))));
  }
});

test("pull requests check catalogs, changelog, packaging and exact coordinated candidates without publishing", () => {
  const workflow = read(".github/workflows/ci.yml");
  assert.match(workflow, /pull_request:/);
  assert.match(workflow, /npm run catalog:check/);
  assert.match(workflow, /npm run changelog:check/);
  assert.match(workflow, /args: -d -u/);
  assert.match(workflow, /uses: actions\/upload-artifact@v7/);
  assert.match(workflow, /name: DoctorsTitanExtensions-\$\{\{ github.sha \}\}/);
  assert.match(workflow, /path: \.release\/DoctorsTitanExtensions-\*\.zip/);
  assert.match(workflow, /if-no-files-found: error/);
  assert.match(workflow, /include-hidden-files: true/);
  assert.match(workflow, /FMM_PEER_ROOT:/);
  assert.match(workflow, /ref: \$\{\{ steps.peer.outputs.ref \}\}/);
  assert.match(JSON.parse(read("compatibility.json")).macroManager, /^[a-f0-9]{40}$/);
  assert.doesNotMatch(workflow, /CF_API_TOKEN|GH_API_TOKEN|contents: write/);
});
