#!/usr/bin/env node
/**
 * merge_settings.js
 *
 * Deep merges workspace project settings with Docker global settings.
 * Docker rules always win for safety-critical fields: deny, hooks.
 * Workspace settings win for everything else: allow, systemPrompt, plugins etc.
 *
 * Usage:
 *   node merge_settings.js <global> <project> <output>
 *
 * Example:
 *   node merge_settings.js ~/.claude/settings.json /workspace/.claude/settings.json /tmp/merged.json
 */

const fs = require("fs");

const [, , globalPath, projectPath, outputPath] = process.argv;

function readJson(filePath) {
  try {
    return JSON.parse(fs.readFileSync(filePath, "utf-8"));
  } catch {
    return {};
  }
}

function mergeArraysUnique(base, override) {
  // Combine both arrays, deduplicate by value
  const combined = [...(base ?? []), ...(override ?? [])];
  return [...new Set(combined)];
}

function mergeSettings(global_, project) {
  const merged = { ...project };

  // --- permissions ---
  // allow: merge both (workspace can add more allowed commands)
  // deny:  Docker deny list always wins — union of both, never remove Docker denies
  merged.permissions = {
    ...project.permissions,
    allow: mergeArraysUnique(
      global_.permissions?.allow,
      project.permissions?.allow
    ),
    deny: mergeArraysUnique(
      global_.permissions?.deny,   // Docker denies always included
      project.permissions?.deny
    ),
  };

  // --- hooks ---
  // Docker hooks (logging, chaining detection) must always run.
  // Merge per hook event: Docker hooks run first, then workspace hooks.
  const globalHooks = global_.hooks ?? {};
  const projectHooks = project.hooks ?? {};
  const allEvents = new Set([
    ...Object.keys(globalHooks),
    ...Object.keys(projectHooks),
  ]);

  merged.hooks = {};
  for (const event of allEvents) {
    const dockerEntries  = globalHooks[event]  ?? [];
    const projectEntries = projectHooks[event] ?? [];
    // Docker hooks run first so logging fires before workspace hooks
    merged.hooks[event] = [...dockerEntries, ...projectEntries];
  }

  // --- systemPrompt ---
  // Prepend Docker rules, append workspace prompt so neither is lost
  const parts = [
    global_.systemPrompt,
    project.systemPrompt,
  ].filter(Boolean);
  if (parts.length) merged.systemPrompt = parts.join("\n\n");

  // --- mcpServers ---
  // Merge global and project MCP servers; project entries override global on name conflict
  if (global_.mcpServers || project.mcpServers) {
    merged.mcpServers = {
      ...(global_.mcpServers ?? {}),
      ...(project.mcpServers ?? {}),
    };
  }

  // --- everything else from global not already handled ---
  // Ensures global keys are not silently dropped from the merged output
  for (const key of Object.keys(global_)) {
    if (!(key in merged)) {
      merged[key] = global_[key];
    }
  }

  return merged;
}

const global_ = readJson(globalPath);
const project  = readJson(projectPath);
const merged   = mergeSettings(global_, project);

fs.writeFileSync(outputPath, JSON.stringify(merged, null, 2));
console.log(`[merge_settings] Written to ${outputPath}`);