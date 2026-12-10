"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const root = join(__dirname, "..");
const read = file => readFileSync(join(root, file), "utf8");

test("Release has production attestation while Debug entitlements stay unchanged", () => {
  assert.match(read("surfly/surfly.entitlements"), /<key>com.apple.developer.devicecheck.appattest-environment<\/key>\s*<string>production<\/string>/);
  assert.doesNotMatch(read("surfly/surfly.debug.entitlements"), /appattest-environment/);
  const initialization = read("surfly/surflyApp.swift");
  assert.match(initialization, /#if DEBUG[\s\S]*AppCheckDebugProviderFactory[\s\S]*#else[\s\S]*SurflyAppCheckProviderFactory[\s\S]*#endif/);
});
test("supporting text meets 4.5:1 on its approved light surfaces", () => {
  const values = read("surfly/Core/Theme/SurflyTheme.swift").match(/static let mutedText = Color\(red: ([\d.]+), green: ([\d.]+), blue: ([\d.]+)\)/).slice(1).map(Number);
  const luminance = rgb => rgb.map(value => value <= .04045 ? value / 12.92 : ((value + .055) / 1.055) ** 2.4)
    .reduce((sum, value, index) => sum + value * [.2126, .7152, .0722][index], 0);
  const surfaces = { white: [1, 1, 1], background: [.97, .98, .98], mint: [.90, .96, .95],
    sand: [.96, .94, .90], coral: [.99, .93, .91] };
  for (const [name, rgb] of Object.entries(surfaces)) {
    const ratio = (luminance(rgb) + .05) / (luminance(values) + .05);
    assert.ok(ratio >= 4.5, name + " contrast " + ratio);
  }
});
