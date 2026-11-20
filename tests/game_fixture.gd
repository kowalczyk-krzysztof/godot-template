class_name GameFixture
extends RefCounted
## Placeholder fixture shared by the project suites. Games replace the
## fields below with their own per-test data (profile, save path, scene
## overrides) and build instances through make_default().


## Key for the name in the snapshot payload.
const SNAPSHOT_KEY_NAME := "name"
## Key for the seed in the snapshot payload.
const SNAPSHOT_KEY_SEED := "seed"
## Default fixture label shared by the var default and the factory.
const DEFAULT_FIXTURE_NAME := "default"


## Human-readable fixture label; the failure output names it.
var fixture_name: String = DEFAULT_FIXTURE_NAME
## Deterministic seed; suites thread it through game RNG setup.
var seed_value: int = 0


## Builds the default fixture suites share.
static func make_default() -> GameFixture:
	var fixture := GameFixture.new()
	fixture.fixture_name = DEFAULT_FIXTURE_NAME
	fixture.seed_value = 0
	return fixture


## Renders this fixture as dump data.
func snapshot() -> Dictionary[String, Variant]:
	return {SNAPSHOT_KEY_NAME: fixture_name, SNAPSHOT_KEY_SEED: seed_value}
