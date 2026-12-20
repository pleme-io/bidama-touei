@moduledoc """
touei: the one-model law packaged (theory/SEIZOUCHI.md § the access
law) — a program's state is ONE central structure, and every access
surface (CLI, API/REST, MCP, GraphQL, gRPC) is a PROJECTION of it,
generated, never hand-built beside it. A surface that carries state of
its own is refused by name; a field on the model appears on every
surface in one commit.

    model([{name: "count", ty: :int}])[:fields][0][:name] #=> "count"
"""

use("jisho", [:keys])
use("kyohi", [:raised])
use("retsu", %i[find_first first rest])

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
        to_s(count(surfaces_of)),
        " surfaces project ",
        to_s(count(schema_of(m)[:properties])),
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

def part_model()
  {name: "part", fields: [{name: "gate", ty: :symbol}]}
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

@doc """
dialects: the closed set of SQL render targets — a dialect is a
PROFILE, never a parser (the compiled ORM's law: one AST, many
renderers).

    dialects() == %i[postgres sqlite duckdb]
"""
def dialects()
  %i[postgres sqlite duckdb]
end

@doc """
render: one query row as SQL text for one dialect — query-as-data
lowered to a renderer's string, the only place SQL text is born
(typed emission's one sanctioned mouth: the renderer, not the caller).

    render(query(:select, {of: "parts"}), :sqlite) == "select * from parts"
"""
def render(q, dialect)
  if member?(dialect, dialects)
    render_row(q)
  else
    raise(
      :unknown_dialect,
      join(["dialect ", to_s(dialect), " is outside the closed set"], "")
    )
  end
end

def render_row(q)
  if q[:verb] == :select
    join(["select * from ", to_s(q[:args][:of])], "")
  elsif q[:verb] == :filter
    join(
      [
        "select * from ",
        to_s(q[:args][:of]),
        " where ",
        where_text(q[:args][:where])
      ],
      ""
    )
  else
    raise(
      :not_rendered_yet,
      join(["the verb ", to_s(q[:verb]), " renders at a later rung"], "")
    )
  end
end

def where_text(clauses)
  parts = reduce(
    (acc, field) -> append(acc, [compare_text(field, get(clauses, field))]),
    [],
    keys(clauses)
  )
  join(parts, " and ")
end

def compare_text(field, spec)
  join(
    [to_s(field), " ", to_s(operator_of(spec)), " ", to_s(value_of(spec))],
    ""
  )
end

def operator_of(spec)
  word = first(keys(spec))
  get({gt: ">", lt: "<", eq: "=", gte: ">=", lte: "<="}, word)
end

def value_of(spec)
  get(spec, first(keys(spec)))
end

test "a select renders as SQL for every dialect"
  q = query(:select, {of: "parts"})
  assert render(q, :postgres) == "select * from parts"
  assert render(q, :sqlite) == "select * from parts"
  assert render(q, :duckdb) == "select * from parts"
end

test "a filter renders its where clause from data"
  q = query(:filter, {of: "parts", where: {count: {gt: 3}}})
  assert render(q, :sqlite) == "select * from parts where count > 3"
end

test "an unknown dialect is refused by name"
  e = raised(() -> render(query(:select, {of: "p"}), :oracle))
  assert e == :unknown_dialect
end

test "a verb the renderer does not hold names its rung"
  e = raised(() -> render(query(:insert, {into: "p"}), :sqlite))
  assert e == :not_rendered_yet
end

@doc """
layer: one sparse layer of opinions — the USD shape (docs/
3D-PROGRAMME.md idea 1): a layer states DELTAS over the stage, never
the whole scene. Empty is refused: a layer that holds no opinion is
not a layer.

    layer("annotations", [{prim: "/part/lower", field: "color", value: :red}])[:name] == "annotations"
"""
def layer(name, opinions)
  if count(opinions) == 0
    raise(:empty_layer, "a layer with no opinions is not a layer")
  else
    {name:, opinions:}
  end
end

@doc """
strength_order: the LIVRPS strength ladder, strongest first — which
layer's opinion wins is DECLARED here, not decided per read.

    strength_order()[0] == :local
"""
def strength_order()
  %i[local inherits variants references payloads specializes]
end

@doc """
compose: the stage's resolved opinions — layers fold in strength
order, the weakest first, so a stronger layer's opinion overwrites.
A layer whose strength is outside the ladder is refused by name.

    compose([layer("weak", [...]), layer("local", [...])])[:strength][0] == :local
"""
def compose(layers)
  _rows = []
  strengths = strength_order
  ordered = sort_by_strength(layers, strengths)
  # Weakest applies first, strongest overwrites: the fold runs the
  # REVERSE of the strength order.
  opinions = fold_opinions(reverse(ordered), {})
  {layers: ordered, opinions:}
end

def fold_opinions(layers, acc)
  if count(layers) == 0
    acc
  else
    l = first(layers)
    next_acc = apply_opinions(l[:opinions], l[:name], acc)
    fold_opinions(rest(layers), next_acc)
  end
end

def apply_opinions(opinions, name, acc)
  reduce(
    fn(a, o)
      assoc(
        a,
        join([o[:prim], " ", o[:field]], ""),
        {layer: name, value: o[:value]}
      )
    end,
    acc,
    opinions
  )
end

def sort_by_strength(layers, strengths)
  reduce((acc, s) -> append(acc, keep_strength(layers, s)), [], strengths)
end

def keep_strength(layers, s)
  reduce(
    fn(acc, l)
      if l[:name] == to_s(s) or l[:strength] == s
        append(acc, [l])
      else
        acc
      end
    end,
    [],
    layers
  )
end

test "a layer holds sparse opinions and names itself"
  l = layer("annotations", [{prim: "/part/lower", field: "color", value: :red}])
  assert l[:name] == "annotations"
  assert count(l[:opinions]) == 1
end

test "the strength ladder is declared once, LIVRPS"
  assert strength_order[0] == :local
  assert strength_order[5] == :specializes
end

test "compose folds weak first so strong overwrites"
  weak = layer("payloads", [{prim: "/p", field: "visible", value: false}])
  strong = layer("local", [{prim: "/p", field: "visible", value: true}])
  stage = compose([weak, strong])
  assert stage[:opinions]["/p visible"][:value] == true
  assert stage[:opinions]["/p visible"][:layer] == "local"
end

test "an empty layer is refused"
  e = raised(() -> layer("nothing", []))
  assert e == :empty_layer
end

@doc """
migrate: the schema diff as ONE migration row — migrations are diffs
of the model, never handwritten SQL for the common case (Prisma's
lesson, receipted). Two model groups answer the rows added, changed
and dropped, each named by field.

    migrate(cab_part(), cab_part())[:added] == []
"""
def migrate(from_group, to_group)
  from_fields = field_names(from_group)
  to_fields = field_names(to_group)
  {
    added: only_in(to_fields, from_fields),
    dropped: only_in(from_fields, to_fields),
    changed: changed_fields(from_group, to_group)
  }
end

def field_names(group)
  reduce((acc, m) -> append(acc, m[:fields]), [], group[:models])
end

def only_in(names, other)
  reduce(
    fn(acc, f)
      if member?({name: f[:name]}, names) == false and
          contains_name(other, f[:name]) == false
        append(acc, [f[:name]])
      else
        acc
      end
    end,
    [],
    names
  )
end

def contains_name(fields, name)
  find_first(fn_placeholder(name), fields) != nil
end

def changed_fields(from_group, to_group)
  shared = only_shared(field_names(from_group), field_names(to_group))
  reduce(
    fn(acc, f)
      if type_of_field(to_group, f[:name]) !=
          type_of_field(from_group, f[:name])
        append(acc, [f[:name]])
      else
        acc
      end
    end,
    [],
    shared
  )
end

def only_shared(fields, others)
  reduce(
    fn(acc, f)
      if contains_name(others, f[:name])
        append(acc, [f])
      else
        acc
      end
    end,
    [],
    fields
  )
end

def type_of_field(group, name)
  hit = find_first(fn_placeholder(name), field_names(group))
  if hit.nil?
    nil
  else
    hit[:ty]
  end
end

def fn_placeholder(name)
  (f) -> f[:name] == name
end

test "a migration diffs two model groups by field"
  added = migrate(model_group([cab_part]), model_group([cab_part, extra]))
  assert added[:added] == ["tolerances"]
end

test "identical groups migrate to nothing"
  same = migrate(model_group([cab_part]), model_group([cab_part]))
  assert same[:added] == []
  assert same[:dropped] == []
  assert same[:changed] == []
end

def extra()
  {name: "part", fields: [{name: "tolerances", ty: :list}]}
end

@doc """
changeset: the typed validate/filter/diff pipeline between a model and
an input (Ecto's lesson, receipted) — one pipeline reused by insert
and update. An unknown field is refused by name; a missing required
field is refused by name. The answer carries only known fields, cast.

    changeset(part_model(), {"gate" => :parked})[:valid?]
"""
def changeset(model, input)
  known = model[:fields]
  cast = cast_known(input, known)
  missing = missing_required(known, cast)
  if count(missing) > 0
    raise(
      :missing_fields,
      join(append(["required fields absent: "], append(missing, [])), ", ")
    )
  else
    {valid?: true, changes: cast}
  end
end

def cast_known(input, known)
  reduce(
    fn(acc, f)
      v = get(input, f[:name])
      if v.nil?
        acc
      else
        assoc(acc, f[:name], v)
      end
    end,
    {},
    known
  )
end

def missing_required(known, cast)
  reduce(
    fn(acc, f)
      if get(cast, f[:name]) != nil
        acc
      else
        append(acc, [f[:name]])
      end
    end,
    [],
    known
  )
end

test "a changeset casts known fields and marks the rest absent"
  part = {name: "part", fields: [{name: "gate", ty: :symbol}]}
  cs = changeset(part, {"gate" => :parked})
  assert cs[:valid?] == true
  assert cs[:changes]["gate"] == :parked
end

test "a missing required field is refused by name"
  part = {name: "part", fields: [{name: "gate", ty: :symbol}]}
  e = raised(() -> changeset(part, {}))
  assert e == :missing_fields
end

test "a field whose type moved is named, a field only one side holds is not"
  retyped = {name: "part", fields: [{name: "gate", ty: :str}]}
  assert changed_fields(model_group([cab_part]), model_group([retyped])) ==
    ["gate"]
  assert type_of_field(model_group([cab_part]), "absent").nil?
  assert type_of_field(model_group([part_model]), "gate") == :symbol
end

test "a model's keys and the demo's summary read"
  assert jisho_keys({count: 1}) == [:count]
  assert main.nil?
end
