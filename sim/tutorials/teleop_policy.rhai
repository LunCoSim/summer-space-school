// ── Space School: tele-op refusal in radio-shadow ────────────────────────────
//
// The lesson's claim — "with the link down you cannot drive by hand" — enforced,
// rather than narrated. Authored as a `LunCoPolicy` prim in this twin's
// `sim/scenes/traverse.usda` (`lunco:policy:sourcePath`), so it registers when the
// course scene loads and is RETRACTED when the prim goes away. That scoping is the
// whole reason it lives with the course and not in the engine's
// `assets/scripting/policy/`: those are global built-ins registered from Rust, and a
// `register_hook()` call from a scenario's `on_start` would leak — there is no
// `unregister_hook` binding, so the rule would survive into every later scene.
//
// ── What this can and cannot do ──────────────────────────────────────────────
//
// It plugs into `rbac.authorize`, which is consulted ONLY on the allow path: the
// compiled role/ownership floor has already said yes. So a policy can FURTHER
// RESTRICT and can never grant. That is the right shape for a refusal — the worst a
// bug here can do is lock someone out, never let them in. It also fails CLOSED: if
// this file stops parsing, or `allow` returns a non-bool, the gate denies.
//
// The hook engine is a bare rhai `Engine` with NO world bridge — no `find()`, no
// `query()`, no `can_reach()`. A policy sees ONLY its `ctx`. That is deliberate
// (hooks must be pure and deterministic), and it is why the fact arrives
// precomputed as `ctx.target_control_path_down` rather than being looked up here —
// the same reason the link kernel passes `terrain_blocked` into its verdict ctx
// instead of letting the policy march the terrain.
//
// Who sets that fact: `ss3_radio_shadow.rhai`, from REAL link geometry
// (`can_reach(radio, "base")` → `SetControlPath`). Nothing in Rust decides that a
// lost link means lost control — a store-and-forward mission would disagree.
//
// The peer is the BASE MAST, not Earth: at 26.04 N Earth sits ≈63.7° up and this
// crater can never hide it. See ss3's header for the full geometry.

/// `true` = allow. Consulted for every command that reaches the gate.
fn allow(ctx) {
    // Only actuation is refused. `SetPorts` is the one true drive command — the
    // keyboard, the API and the autopilot all funnel into it — so gating it is
    // gating "driving", while everything else (possess, query, camera, the tutorial's
    // own commands) stays available. A student in a blackout must still be able to
    // look around and read the HUD; they just cannot make the rover move.
    if ctx.capability != "SetPorts" {
        return true;
    }

    // Autonomy is exempt, and that is the LESSON, not a loophole: the rover is not
    // disabled in radio-shadow, it is on its own. Onboard software keeps driving the
    // plan it was handed; only the human hand on the wheel is refused. (In standalone
    // the autopilot reaches ports through the scripted path rather than this gate, so
    // this arm matters once a real AiAgent session drives over the wire.)
    if ctx.role == "AiAgent" {
        return true;
    }

    // The fact, precomputed into the ctx: can a command reach this vessel at all?
    !ctx.target_control_path_down
}
