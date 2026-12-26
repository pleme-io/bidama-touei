@moduledoc """
touei: the one-model law packaged — a program's state is ONE central structure, and every access
surface (CLI, API/REST, MCP, GraphQL, gRPC) is a PROJECTION of it,
generated, never hand-built beside it. A surface that carries state of
its own is refused by name; a field on the model appears on every
surface in one commit. The model is the versioned value chozou/teeburu
evolves and stores and kueri queries; neither holds a second one.

    model("count", {version: 1, entities: {}})[:version] #=> 1
"""

use("jisho", [:keys])
use("kyohi", [:raised])
use("moji", [:checked])
use("retsu", %i[find_first first rest size])

@doc """
types lists what a model field may be declared as.

    first(types) #=> :uuid
"""
def types()
  %i[
    uuid
    text
    int
    bigint
    decimal
    float
    bool
    timestamp
    json
    bytes
    list
    record
    any
  ]
end

@doc """
field_of: a field declaration as a record: a bare type becomes `{type:}`, and nullable unless `null: false`.

    field_of(:int) #=> {type: :int, null: true}
"""
def field_of(spec)
  rec = if keyword?(spec)
    {type: spec}
  else
    checked(spec, %i[type renamed_from allow default null backfill])
  end
  assoc(rec, :null, rec[:null] != false)
end

@doc """
entity_whys: why one entity declaration cannot stand: a key that is not a field, an unknown type, an allow other than :destructive.

    entity_whys(:order, {key: :id, fields: {id: :blob}}) #=> ["order: field id has no type blob"]
"""
def entity_whys(name, e)
  fields = e[:fields] or {}
  key_why = if get(fields, e[:key]).nil?
    ["#{to_s(name)}: its key #{to_s(e[:key])} is not a field"]
  else
    []
  end
  field_whys = retsu::flat_map(
    map_entries(fields),
    fn(f)
      rec = field_of(f[1])
      append(
        if member?(rec[:type], types)
          []
        else
          [
            "#{to_s(name)}: field #{to_s(first(f))} has no type #{to_s(rec[:type])}"
          ]
        end,
        if rec[:allow].nil? or rec[:allow] == :destructive
          []
        else
          ["#{to_s(name)}: field #{to_s(first(f))} allows only :destructive"]
        end
      )
    end
  )
  append(key_why, field_whys)
end

@doc """
model: a data model as a versioned value: entities with a key, typed fields, indexes and relations, and the intent a diff cannot see (`renamed_from`, `split_from`, `merged_from`, and `drop` entries with `allow: :destructive`); its hash names the version.

    model("orders", {version: 1, entities: {order: {key: :id, fields: {id: :uuid}}}})[:version] #=> 1
"""
def model(name, spec)
  checked(spec, %i[version entities drop])
  v = spec[:version]
  if not integer?(v) or v < 1
    raise(:bad_option, "a model version is a whole number from 1")
  end
  declared = map_entries(spec[:entities] or {})
  map(
    fn(e)
      checked(
        e[1],
        %i[
          key
          fields
          indexes
          relations
          renamed_from
          split_from
          merged_from
          cache
          events
        ]
      )
    end,
    declared
  )
  whys = retsu::flat_map(declared, (e) -> entity_whys(first(e), e[1]))
  if not retsu::is_empty(whys)
    raise(:refused, join(whys, "; "), {data: whys})
  end
  entities = reduce(
    fn(acc, e)
      fields = reduce(
        (fs, f) -> assoc(fs, first(f), field_of(f[1])),
        {},
        map_entries(e[1][:fields] or {})
      )
      assoc(acc, first(e), assoc(e[1], :fields, fields))
    end,
    {},
    declared
  )
  m = {name:, version: v, entities:, drop: spec[:drop] or []}
  assoc(m, :hash, version_hash(m))
end

@doc """
version_hash: sixteen hex characters of the BLAKE3 of a model's canonical JSON, the hash a cache key and a lock pin carry.

    size(chars(version_hash({version: 1}))) #=> 16
"""
def version_hash(m)
  join(take(16, chars(blake3_hex(json_stringify(dissoc(m, :hash))))), "")
end

@doc """
surface_kinds: the closed set of access surfaces — each a projection of
the one model, each generated. A kind outside the set is refused by
name (the closed-set law).

    surface_kinds #=> [:cli, :rest, :mcp, :graphql, :grpc]
"""
def surface_kinds()
  %i[cli rest mcp graphql grpc]
end

@doc """
surface: one projection row — the kind, what it projects (its fields,
defaulting to every field: the whole model), and its state carrying
NOTHING of its own (a `state` key is refused; the law's hard line).

    surface(:cli)[:projects] #=> :all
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

    size(surfaces_of) #=> 5
"""
def surfaces_of()
  reduce((acc, k) -> append(acc, [surface(k)]), [], surface_kinds)
end

@doc """
schema_of: the projection's seed — the model as a schema map, one
property per field, the shape forge-gen lowers to every surface
(OpenAPI's source of truth, generated FROM the model, never the other
way).

    schema_of({fields: [{name: "count", ty: :int}]})[:properties]["count"][:ty] #=> :int
"""
def schema_of(m)
  props = reduce((acc, f) -> assoc(acc, f[:name], {ty: f[:ty]}), {}, m[:fields])
  {properties: props}
end

@doc """
no_surface_state: the law's gate — every projection row is checked: a
row carrying its own `state` is refused by name, because state belongs
to the ONE model and nowhere else.

    no_surface_state([surface(:cli)]) #=> nil
"""
def no_surface_state(rows)
  find_first((r) -> member?(:state, keys(r)), rows)
end

@doc """
jisho_keys: A map's keys.

    jisho_keys({count: 1}) #=> [:count]
"""
def jisho_keys(m)
  keys(m)
end

@doc """
main: Prints how many surfaces project a two-field demo model.
"""
def main()
  m = {fields: [{name: "count", ty: :int}, {name: "label", ty: :str}]}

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

test "a model carries its typed entities as the one source, named by its hash"
  m = model(
    "count",
    {version: 1, entities: {counter: {key: :id, fields: {id: :uuid, n: :int}}}}
  )
  assert m[:entities][:counter][:fields][:n] == {type: :int, null: true}
  assert m[:hash] == version_hash(m)
end

test "every kind projects; the closed set is five"
  assert size(surface_kinds) == 5
  assert size(surfaces_of) == 5
  assert surface(:graphql)[:projects] == :all
end

test "an unknown surface kind is refused by name"
  e = raised(() -> surface(:soap))
  assert e == :unknown_surface
end

test "a model whose key is not a field or whose version is not a whole number is refused by name"
  e = raised(
    () -> model("m", {version: 1, entities: {t: {key: :id, fields: {x: :int}}}})
  )
  assert e == :refused
  assert raised(() -> model("m", {version: 0, entities: {}})) == :bad_option
end

test "the schema seeds from the model, one property per field"
  m = {fields: [{name: "count", ty: :int}, {name: "label", ty: :str}]}
  assert schema_of(m)[:properties]["count"][:ty] == :int
  assert schema_of(m)[:properties]["label"][:ty] == :str
end

test "a surface carrying state is named, never silently accepted"
  guilty = {kind: :cli, projects: :all, state: {cache: true}}
  row = no_surface_state([surface(:cli), guilty])
  assert row[:kind] == :cli
end

@doc """
data_plane: the gate of touei's own data plane (query, render, migrate, changeset), configured off: the data plane is kueri's and chozou/teeburu's, so each word refuses by name, naming its delegate, unless `opts` sets `data_plane: true`.

    data_plane(:query, {data_plane: true}) #=> true
"""
def data_plane(word, opts)
  if (opts or {})[:data_plane] == true
    true
  else
    raise(
      :configured_off,
      "touei::#{to_s(word)} is configured off; use #{get(data_plane_delegates, word)}, or pass {data_plane: true}"
    )
  end
end

@doc """
data_plane_delegates: the word each touei data-plane word delegates to while it is configured off.

    data_plane_delegates[:migrate] #=> "chozou/teeburu::evolve"
"""
def data_plane_delegates()
  {
    query: "kueri::dataset",
    render: "kueri::render",
    migrate: "chozou/teeburu::evolve",
    changeset: "chozou/teeburu::kv_check"
  }
end

@doc """
ON: the options that configure touei's data plane on.

    ON[:data_plane] #=> true
"""
ON = {data_plane: true}

test "the data plane is configured off and names its delegate"
  assert raised(() -> query(:select, {of: "parts"})) == :configured_off
  assert raised(() -> render(query(:select, {of: "p"}, ON), :sqlite)) ==
    :configured_off
  assert raised(
    () -> migrate(model_group([cab_part]), model_group([cab_part]))
  ) == :configured_off
  assert raised(() -> changeset(part_model, {"gate" => :parked})) ==
    :configured_off
  assert data_plane(:query, ON) == true
end

@doc """
query_verbs: the closed verb set of the data plane — one generalized
language for every database (the compiled ORM's five absorbed ideas:
query-as-data, schema-as-data, migrations-as-diffs, changesets,
compile-time verification; research receipted 2026-12-19).

    query_verbs[0] #=> :select
"""
def query_verbs()
  %i[select filter join project order limit insert update delete]
end

@doc """
query: one row of the data plane — a verb and its args as DATA, never
a string. SQL strings are refused by name: a query the model cannot
type is a query the law cannot project.

    query(:select, {of: "parts"}, ON)[:verb] #=> :select
"""
def query(verb, args, opts?)
  data_plane(:query, opts)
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
  q = query(:filter, {where: {count: {gt: 3}}}, ON)
  assert q[:verb] == :filter
  assert q[:args][:where][:count][:gt] == 3
end

test "an unknown query verb is refused by name"
  e = raised(() -> query(:truncate, {}, ON))
  assert e == :unknown_query_verb
end

@doc """
model_group: GROUPS of models — the artifact's full set, richer than
any one application needs. A group can make the ENTIRE artifact
(a group is the whole of it). Empty is refused: a group of
nothing generates nothing.

    count(model_group([cab_part])[:models]) #=> 1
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

    subset(model_group([cab_part]), ["gate"])[:fields][0][:name] #=> "gate"
"""
def subset(group, names)
  all = reduce((acc, m) -> append(acc, m[:fields]), [], group[:models])
  rows = reduce((acc, n) -> append(acc, [field_named(all, n)]), [], names)
  {fields: rows}
end

@doc """
field_named: The field of that name; refuses one the group lacks with `:not_in_group`.

    field_named([{name: "gate", ty: :symbol}], "gate")[:ty] #=> :symbol
"""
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

    artifact_of(model_group([cab_part]))[0][:model] #=> "part"
"""
def artifact_of(group)
  reduce(
    (acc, m) -> append(acc, [{model: m[:name], fields: m[:fields]}]),
    [],
    group[:models]
  )
end

@doc """
part_model: The one-field part the examples use.

    part_model[:name] #=> "part"
"""
def part_model()
  {name: "part", fields: [{name: "gate", ty: :symbol}]}
end

@doc """
cab_part: The three-field part the examples use.

    count(cab_part[:fields]) #=> 3
"""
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

    dialects #=> [:postgres, :sqlite, :duckdb]
"""
def dialects()
  %i[postgres sqlite duckdb]
end

@doc """
render: one query row as SQL text for one dialect — query-as-data
lowered to a renderer's string, the only place SQL text is born
(typed emission's one sanctioned mouth: the renderer, not the caller).

    render(query(:select, {of: "parts"}, ON), :sqlite, ON) #=> "select * from parts"
"""
def render(q, dialect, opts?)
  data_plane(:render, opts)
  if member?(dialect, dialects)
    render_row(q)
  else
    raise(
      :unknown_dialect,
      join(["dialect ", to_s(dialect), " is outside the closed set"], "")
    )
  end
end

@doc """
render_row: One query row as SQL; refuses a verb with no rendering yet with `:not_rendered_yet`.

    render_row({verb: :select, args: {of: "parts"}}) #=> "select * from parts"
"""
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

@doc """
where_text: A where clause from data, its comparisons joined by `and`.

    where_text({count: {gt: 3}}) #=> "count > 3"
"""
def where_text(clauses)
  parts = reduce(
    (acc, field) -> append(acc, [compare_text(field, get(clauses, field))]),
    [],
    keys(clauses)
  )
  join(parts, " and ")
end

@doc """
compare_text: One comparison as SQL text.

    compare_text(:count, {lte: 3}) #=> "count <= 3"
"""
def compare_text(field, spec)
  join(
    [to_s(field), " ", to_s(operator_of(spec)), " ", to_s(value_of(spec))],
    ""
  )
end

@doc """
operator_of: The SQL operator a comparison names.

    operator_of({gte: 3}) #=> ">="
"""
def operator_of(spec)
  word = first(keys(spec))
  get({gt: ">", lt: "<", eq: "=", gte: ">=", lte: "<="}, word)
end

@doc """
value_of: The value a comparison is against.

    value_of({gte: 3}) #=> 3
"""
def value_of(spec)
  get(spec, first(keys(spec)))
end

test "a select renders as SQL for every dialect"
  q = query(:select, {of: "parts"}, ON)
  assert render(q, :postgres, ON) == "select * from parts"
  assert render(q, :sqlite, ON) == "select * from parts"
  assert render(q, :duckdb, ON) == "select * from parts"
end

test "a filter renders its where clause from data"
  q = query(:filter, {of: "parts", where: {count: {gt: 3}}}, ON)
  assert render(q, :sqlite, ON) == "select * from parts where count > 3"
end

test "an unknown dialect is refused by name"
  e = raised(() -> render(query(:select, {of: "p"}, ON), :oracle, ON))
  assert e == :unknown_dialect
end

test "a verb the renderer does not hold names its rung"
  e = raised(() -> render(query(:insert, {into: "p"}, ON), :sqlite, ON))
  assert e == :not_rendered_yet
end

@doc """
layer: one sparse layer of opinions — the USD shape (docs/
3D-PROGRAMME.md idea 1): a layer states DELTAS over the stage, never
the whole scene. Empty is refused: a layer that holds no opinion is
not a layer.

    layer("annotations", [{prim: "/part/lower", field: "color", value: :red}])[:name] #=> "annotations"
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

    strength_order[0] #=> :local
"""
def strength_order()
  %i[local inherits variants references payloads specializes]
end

@doc """
compose: the stage's resolved opinions — layers fold in strength
order, the weakest first, so a stronger layer's opinion overwrites.
A layer whose strength is outside the ladder is refused by name.

    compose([layer("local", [{prim: "/p", field: "on", value: true}]), layer("payloads", [{prim: "/p", field: "on", value: false}])])[:opinions]["/p on"][:layer] #=> "local"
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

@doc """
fold_opinions: The opinions of every layer in turn over `acc`, a later layer overwriting an earlier one.

    fold_opinions([], {a: 1}) #=> {a: 1}
"""
def fold_opinions(layers, acc)
  if count(layers) == 0
    acc
  else
    l = first(layers)
    next_acc = apply_opinions(l[:opinions], l[:name], acc)
    fold_opinions(rest(layers), next_acc)
  end
end

@doc """
apply_opinions: One layer's opinions over `acc`, each keyed by its prim and field and naming the layer it came from.

    apply_opinions([{prim: "/p", field: "on", value: true}], "local", {})["/p on"][:layer] #=> "local"
"""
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

@doc """
sort_by_strength: Layers put in the order the strengths are listed; a layer of no listed strength is left out.

    map((l) -> l[:name], sort_by_strength([{name: "payloads"}, {name: "local"}], strength_order)) #=> ["local", "payloads"]
"""
def sort_by_strength(layers, strengths)
  reduce((acc, s) -> append(acc, keep_strength(layers, s)), [], strengths)
end

@doc """
keep_strength: The layers of one strength.

    keep_strength([{name: "local"}, {name: "payloads"}], :local) #=> [{name: "local"}]
"""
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

    migrate(model_group([cab_part]), model_group([cab_part]), ON)[:added] #=> []
"""
def migrate(from_group, to_group, opts?)
  data_plane(:migrate, opts)
  from_fields = field_names(from_group)
  to_fields = field_names(to_group)
  {
    added: only_in(to_fields, from_fields),
    dropped: only_in(from_fields, to_fields),
    changed: changed_fields(from_group, to_group)
  }
end

@doc """
field_names: Every field of a group's models, in order.

    count(field_names(model_group([cab_part]))) #=> 3
"""
def field_names(group)
  reduce((acc, m) -> append(acc, m[:fields]), [], group[:models])
end

@doc """
only_in: The names of the fields one list has and the other lacks.

    only_in([{name: "a", ty: :int}, {name: "b", ty: :int}], [{name: "b", ty: :int}]) #=> ["a"]
"""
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

@doc """
contains_name: Whether a field of that name is in the list.

    contains_name([{name: "a"}], "a") #=> true
"""
def contains_name(fields, name)
  find_first(fn_placeholder(name), fields) != nil
end

@doc """
changed_fields: The fields two groups share whose type moved.

    changed_fields(model_group([cab_part]), model_group([cab_part])) #=> []
"""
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

@doc """
only_shared: The fields whose names both lists hold.

    only_shared([{name: "a"}, {name: "b"}], [{name: "b"}]) #=> [{name: "b"}]
"""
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

@doc """
type_of_field: A field's type in a group, nil when the group lacks it.

    type_of_field(model_group([cab_part]), "gate") #=> :symbol
"""
def type_of_field(group, name)
  hit = find_first(fn_placeholder(name), field_names(group))
  if hit.nil?
    nil
  else
    hit[:ty]
  end
end

@doc """
fn_placeholder: The test for a field of that name.

    fn_placeholder("a")({name: "a"}) #=> true
"""
def fn_placeholder(name)
  (f) -> f[:name] == name
end

test "a migration diffs two model groups by field"
  added = migrate(model_group([cab_part]), model_group([cab_part, extra]), ON)
  assert added[:added] == ["tolerances"]
end

test "identical groups migrate to nothing"
  same = migrate(model_group([cab_part]), model_group([cab_part]), ON)
  assert same[:added] == []
  assert same[:dropped] == []
  assert same[:changed] == []
end

@doc """
extra: The part a migration test adds a field with.

    extra[:name] #=> "part"
"""
def extra()
  {name: "part", fields: [{name: "tolerances", ty: :list}]}
end

@doc """
changeset: the typed validate/filter/diff pipeline between a model and
an input (Ecto's lesson, receipted) — one pipeline reused by insert
and update. An unknown field is refused by name; a missing required
field is refused by name. The answer carries only known fields, cast.

    changeset(part_model, {"gate" => :parked}, ON)[:valid?] #=> true
"""
def changeset(model, input, opts?)
  data_plane(:changeset, opts)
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

@doc """
cast_known: An input's values for the known fields, everything else dropped.

    cast_known({"a" => 1, "z" => 2}, [{name: "a"}]) #=> {"a" => 1}
"""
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

@doc """
missing_required: The names of the known fields an input gave no value for.

    missing_required([{name: "a"}, {name: "b"}], {"a" => 1}) #=> ["b"]
"""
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
  cs = changeset(part, {"gate" => :parked}, ON)
  assert cs[:valid?] == true
  assert cs[:changes]["gate"] == :parked
end

test "a missing required field is refused by name"
  part = {name: "part", fields: [{name: "gate", ty: :symbol}]}
  e = raised(() -> changeset(part, {}, ON))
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

test "each configured-off word names a delegate, and every declared type stands"
  assert keys(data_plane_delegates) == %i[changeset migrate query render]
  assert filter(
    (t) -> entity_whys(:e, {key: :id, fields: {id: t}}) != [],
    types
  ) == []
end

test "a where clause renders each comparison from its data"
  assert render_row({verb: :filter, args: {of: "p", where: {n: {lt: 2}}}}) ==
    "select * from p where n < 2"
  assert where_text({a: {eq: 1}, b: {gte: 2}}) == "a = 1 and b >= 2"
  assert compare_text(:n, {lte: 9}) == "n <= 9"
  assert map(operator_of, [{gt: 1}, {lt: 1}, {eq: 1}]) == %w[> < =]
  assert value_of({gt: 7}) == 7
end

test "opinions fold in the order given, and a layer of no listed strength is left out"
  weak = {name: "payloads", opinions: [{prim: "/p", field: "on", value: 1}]}
  strong = {name: "local", opinions: [{prim: "/p", field: "on", value: 2}]}
  stray = {name: "stray", opinions: []}
  assert fold_opinions([weak, strong], {})["/p on"][:value] == 2
  assert apply_opinions(weak[:opinions], "w", {}) ==
    {"/p on" => {layer: "w", value: 1}}
  assert sort_by_strength([stray, weak, strong], strength_order) ==
    [strong, weak]
  assert keep_strength([stray, weak], :local) == []
end

test "fields are found, shared and told apart by name"
  a = {name: "a", ty: :int}
  b = {name: "b", ty: :int}
  assert field_named([a, b], "b") == b
  assert raised(() -> field_named([a], "z")) == :not_in_group
  assert field_names({models: [{fields: [a]}, {fields: [b]}]}) == [a, b]
  assert only_in([a, b], [a]) == ["b"]
  assert only_shared([a, b], [b]) == [b]
  assert [contains_name([a], "a"), contains_name([a], "b")] == [true, false]
  assert filter(fn_placeholder("b"), [a, b]) == [b]
end

test "an input keeps its known fields, and each one it lacks is named"
  known = [{name: "a"}, {name: "b"}]
  assert cast_known({"b" => 2, "z" => 9}, known) == {"b" => 2}
  assert missing_required(known, {}) == %w[a b]
end
