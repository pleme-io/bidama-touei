@moduledoc """
touei: the one-model law packaged (theory/SEIZOUCHI.md § the access
law) — a program's state is ONE central structure, and every access
surface (CLI, API/REST, MCP, GraphQL, gRPC) is a PROJECTION of it,
generated, never hand-built beside it. A surface that carries state of
its own is refused by name; a field on the model appears on every
surface in one commit.

    model([{name: "count", ty: :int}])[:fields][0][:name] == "count"
"""

use("jisho", [:keys])
use("kyohi", [:raised])
use("retsu", [:find_first])

@doc """
model: the central structure — typed fields, the ONE source of truth
every surface projects. An empty model is refused: a structure that
holds nothing projects nothing and names nothing (the law's floor).

    model([{name: "count", ty: :int}])[:fields] |> size() == 1
"""
def model(fields)
  if retsu::size(fields) == 0
    raise(:empty_model, "a model with no fields projects nothing")
  else
    {fields:}
  end
end

@doc """
surface_kinds: the closed set of access surfaces — each a projection of
the one model, each generated. A kind outside the set is refused by
name (the closed-set law).

    surface_kinds() == %i[cli rest mcp graphql grpc]
"""
def surface_kinds()
  %i[cli rest mcp graphql grpc]
end

@doc """
surface: one projection row — the kind, what it projects (its fields,
defaulting to every field: the whole model), and its state carrying
NOTHING of its own (a `state` key is refused; the law's hard line).

    surface(:cli)[:projects] == :all
"""
def surface(kind)
  if member?(kind, surface_kinds)
    {kind:, projects: :all}
  else
    raise(
      :unknown_surface,
      join(["surface ", to_s(kind), " is outside the closed set"], "")
    )
  end
end

@doc """
surfaces_of: the derived default — every kind projects the whole model.
Configure one off by omitting it from the list you pass onward, never
by deleting the kind from the closed set (configure off, not delete).

    surfaces_of() |> size() == 5
"""
def surfaces_of()
  reduce((acc, k) -> append(acc, [surface(k)]), [], surface_kinds)
end

@doc """
schema_of: the projection's seed — the model as a schema map, one
property per field, the shape forge-gen lowers to every surface
(OpenAPI's source of truth, generated FROM the model, never the other
way).

    schema_of(m)[:properties]["count"][:ty] == :int
"""
def schema_of(m)
  props = reduce((acc, f) -> assoc(acc, f[:name], {ty: f[:ty]}), {}, m[:fields])
  {properties: props}
end

@doc """
no_surface_state: the law's gate — every projection row is checked: a
row carrying its own `state` is refused by name, because state belongs
to the ONE model and nowhere else.

    no_surface_state([surface(:cli)]) == nil
"""
def no_surface_state(rows)
  find_first((r) -> member?(:state, keys(r)), rows)
end

def jisho_keys(m)
  keys(m)
end

def main()
  m = model([{name: "count", ty: :int}, {name: "label", ty: :str}])

  write_stdout(
    join(
      [
        to_s(retsu::size(surfaces_of)),
        " surfaces project ",
        to_s(retsu::size(schema_of(m)[:properties])),
        " fields"
      ],
      ""
    )
  )
end

test "a model carries its typed fields as the one source"
  m = model([{name: "count", ty: :int}])
  assert m[:fields][0][:name] == "count"
  assert m[:fields][0][:ty] == :int
end

test "every kind projects; the closed set is five"
  assert retsu::size(surface_kinds) == 5
  assert retsu::size(surfaces_of) == 5
  assert surface(:graphql)[:projects] == :all
end

test "an unknown surface kind is refused by name"
  e = raised(() -> surface(:soap))
  assert e == :unknown_surface
end

test "an empty model is refused"
  e = raised(() -> model([]))
  assert e == :empty_model
end

test "the schema seeds from the model, one property per field"
  m = model([{name: "count", ty: :int}, {name: "label", ty: :str}])
  assert schema_of(m)[:properties]["count"][:ty] == :int
  assert schema_of(m)[:properties]["label"][:ty] == :str
end

test "a surface carrying state is named, never silently accepted"
  guilty = {kind: :cli, projects: :all, state: {cache: true}}
  row = no_surface_state([surface(:cli), guilty])
  assert row[:kind] == :cli
end

@doc """
query_verbs: the closed verb set of the data plane — one generalized
language for every database (the compiled ORM's five absorbed ideas:
query-as-data, schema-as-data, migrations-as-diffs, changesets,
compile-time verification; research receipted 2026-12-19).

    query_verbs[0] == :select
"""
def query_verbs()
  %i[select filter join project order limit insert update delete]
end

@doc """
query: one row of the data plane — a verb and its args as DATA, never
a string. SQL strings are refused by name: a query the model cannot
type is a query the law cannot project.

    query(:select, {of: "parts"})[:verb] == :select
"""
def query(verb, args)
  if member?(verb, query_verbs)
    {verb:, args:}
  else
    raise(
      :unknown_query_verb,
      join(["query verb ", to_s(verb), " is outside the closed set"], "")
    )
  end
end

test "the data plane's verb set is closed and queries are data"
  assert count(query_verbs) == 9
  q = query(:filter, {where: {count: {gt: 3}}})
  assert q[:verb] == :filter
  assert q[:args][:where][:count][:gt] == 3
end

test "an unknown query verb is refused by name"
  e = raised(() -> query(:truncate, {}))
  assert e == :unknown_query_verb
end

@doc """
model_group: GROUPS of models — the artifact's full set, richer than
any one application needs. A group can make the ENTIRE artifact
(SEIZOUCHI § the model-group law). Empty is refused: a group of
nothing generates nothing.

    count(model_group([cab_part()])[:models]) == 1
"""
def model_group(models)
  if count(models) == 0
    raise(:empty_group, "a model group of nothing generates no artifact")
  else
    {models:}
  end
end

@doc """
subset: the application's projection — the named fields of the group's
models, the app's runtime state. A name the group does not hold is
refused by name: an app state the artifact cannot source is a state the
law does not grant (the artifact is the elder).

    subset(model_group([cab_part()]), ["gate"])[:fields][0][:name] == "gate"
"""
def subset(group, names)
  all = reduce((acc, m) -> append(acc, m[:fields]), [], group[:models])
  rows = reduce((acc, n) -> append(acc, [field_named(all, n)]), [], names)
  {fields: rows}
end

def field_named(fields, name)
  hit = find_first((f) -> f[:name] == name, fields)
  if hit.nil?
    raise(
      :not_in_group,
      join(["field ", name, " is not in the model group"], "")
    )
  else
    hit
  end
end

@doc """
artifact_of: the generator's first rung — the group as the artifact's
diffable rows, one row per model. The reusable libraries grow this into
the full tatara-lisp artifact; the diff boundary starts here.

    artifact_of(model_group([cab_part()]))[0][:model] == "part"
"""
def artifact_of(group)
  reduce(
    (acc, m) -> append(acc, [{model: m[:name], fields: m[:fields]}]),
    [],
    group[:models]
  )
end

def cab_part()
  {
    name: "part",
    fields: [
      {name: "part", ty: :map},
      {name: "gate", ty: :symbol},
      {name: "controls", ty: :list}
    ]
  }
end

test "a group holds models and generates the artifact's rows"
  g = model_group([cab_part])
  assert count(g[:models]) == 1
  assert artifact_of(g)[0][:model] == "part"
end

test "the subset projects the app's fields from the group"
  s = subset(model_group([cab_part]), %w[gate controls])
  assert count(s[:fields]) == 2
  assert s[:fields][0][:name] == "gate"
end

test "a field outside the group is refused by name"
  e = raised(() -> subset(model_group([cab_part]), ["cache"]))
  assert e == :not_in_group
end

test "an empty group is refused"
  e = raised(() -> model_group([]))
  assert e == :empty_group
end
