"""Build dictionary and ChartDB metadata from the same SQL as Studio.

No database connections, row estimates or credential material. Only structural
DDL is inspected. View output types are resolved from projected columns and
the specific aggregate expressions in this repository.
"""
from collections import defaultdict
import re

from pglast import ast
from pglast.stream import RawStream

from studio_schema import auto_name, compile_map, key, names, statements


def sql(node):
    return RawStream()(node) if node else ""


def view_types(view, model):
    sources = {}

    def source(rel):
        if isinstance(rel, ast.JoinExpr):
            source(rel.larg)
            source(rel.rarg)
            return
        sources[rel.alias.aliasname if rel.alias else rel.relname] = {
            col: typ for col, typ, _, _ in model["tables"][key(rel)]
        }

    def infer(expr):
        if isinstance(expr, ast.ColumnRef):
            fields = names(expr.fields)
            if len(fields) == 2:
                return sources[fields[0]][fields[1]]
            matches = [cols[fields[0]] for cols in sources.values() if fields[0] in cols]
            if len(matches) == 1:
                return matches[0]
        if isinstance(expr, ast.FuncCall):
            func = names(expr.funcname)[-1]
            if func == "count":
                return "bigint"
            if func in {"min", "max"}:
                return infer(expr.args[0])
        if isinstance(expr, ast.A_Expr) and names(expr.name) == ["-"]:
            if infer(expr.lexpr) == infer(expr.rexpr) == "integer":
                return "integer"
        raise ValueError(f"Review projected type in {key(view.view)}")

    for table in view.query.fromClause:
        source(table)
    return [infer(t.val) for t in view.query.targetList]


def data_type(typ):
    base, length, scale = re.fullmatch(r"(\w+)(?:\((\d+)(?:, *(\d+))?\))?", typ).groups()
    return dict(
        type={"varchar": "character varying", "char": "character",
              "timestamptz": "timestamp with time zone"}.get(base, base),
        character_maximum_length=length if base in ("varchar", "char") else None,
        precision=dict(precision=int(length), scale=int(scale)) if scale else None,
    )


def build_metadata():
    model = compile_map()
    defaults, identities, generated, fks, indexes = {}, set(), {}, {}, {}
    checks, exclusions, projections = [], defaultdict(list), {}

    def index(table, label, parts, method, unique=False, primary=False, predicate="", nulls=False):
        if (table, label) in indexes:
            raise ValueError(f"Index already recorded for {table}.{label}")
        indexes[table, label] = [
            dict(name=label, column=field, display=expression, index_type=method,
                 unique=unique, primary=primary, predicate=predicate,
                 nulls_not_distinct=nulls, column_position=i)
            for i, (field, expression) in enumerate(parts, 1)
        ]

    def constraint(table, item, field=None):
        if isinstance(item, ast.ColumnDef):
            for spec in item.constraints or []:
                constraint(table, spec, item.colname)
            return
        kind = item.contype.name
        if kind == "CONSTR_DEFAULT":
            defaults[table, field] = sql(item.raw_expr)
        elif kind == "CONSTR_IDENTITY":
            identities.add((table, field))
        elif kind == "CONSTR_GENERATED":
            generated[table, field] = sql(item)
        elif kind == "CONSTR_FOREIGN":
            local = [field] if field else names(item.fk_attrs)
            label = item.conname or auto_name(table, local, "fkey")
            fks[table, label] = sql(item)
        elif kind == "CONSTR_CHECK":
            checks.append((table, sql(item.raw_expr)))
        elif kind in {"CONSTR_PRIMARY", "CONSTR_UNIQUE"}:
            cols = [field] if field else names(item.keys)
            primary = kind == "CONSTR_PRIMARY"
            label = item.conname or (table.split(".")[1] + "_pkey" if primary
                                      else auto_name(table, cols, "key"))
            index(table, label, [(c, c) for c in cols], "btree", True, primary,
                  nulls=item.nulls_not_distinct)
        elif kind == "CONSTR_EXCLUSION":
            exclusions[table].append(sql(item))
            parts = [(x.name, sql(x)) for x, _ in item.exclusions]
            label = item.conname or auto_name(table, [c or "expr" for c, _ in parts], "excl")
            index(table, label, parts, item.access_method, predicate=sql(item.where_clause))
        elif kind not in {"CONSTR_NOTNULL", "CONSTR_NULL"}:
            raise ValueError(f"Unhandled column constraint {kind} in {table}")

    for _, stmt in statements():
        if isinstance(stmt, ast.CreateStmt):
            for item in stmt.tableElts:
                constraint(key(stmt.relation), item)
        elif isinstance(stmt, ast.AlterTableStmt):
            table = key(stmt.relation)
            for cmd in stmt.cmds:
                if cmd.subtype.name in {"AT_AddColumn", "AT_AddConstraint"}:
                    constraint(table, cmd.def_)
                elif cmd.subtype.name == "AT_DropConstraint":
                    if (table, cmd.name) in indexes:
                        del indexes[table, cmd.name]
                    else:
                        del fks[table, cmd.name]
        elif isinstance(stmt, ast.IndexStmt):
            parts = [(x.name, sql(x)) for x in stmt.indexParams]
            index(key(stmt.relation), stmt.idxname, parts, stmt.accessMethod,
                  stmt.unique, predicate=sql(stmt.whereClause), nulls=stmt.nulls_not_distinct)
        elif isinstance(stmt, ast.ViewStmt):
            projections[key(stmt.view)] = view_types(stmt, model)

    def ref(fq):
        schema, table = fq.split(".")
        return dict(schema=schema, table=table)

    meta = dict(tables=[], columns=[], views=[], pk_info=[], fk_info=[], indexes=[],
                check_constraints=[], version=model["version"])
    for table, columns in model["tables"].items():
        meta["tables"].append(ref(table))
        if table in projections:
            schema, view = table.split(".")
            meta["views"].append(dict(schema=schema, view_name=view))
        for pos, (col, typ, nullable, pk) in enumerate(columns):
            if pk:
                meta["pk_info"].append(dict(**ref(table), column=col))
            info = data_type(typ or projections[table][pos])
            meta["columns"].append(dict(
                **ref(table), **info, name=col, ordinal_position=pos + 1,
                nullable=True if table in projections else nullable,
                default=defaults.get((table, col), ""), is_identity=(table, col) in identities,
                generated=generated.get((table, col), ""), view=table in projections,
            ))
    for child, parent, label, local, remote in model["links"]:
        schema, name = parent.split(".")
        for left, right in zip(local, remote, strict=True):
            meta["fk_info"].append(dict(**ref(child), column=left, foreign_key_name=label,
                                       reference_schema=schema, reference_table=name,
                                       reference_column=right, fk_def=fks[child, label]))
    for (table, _), rows in indexes.items():
        meta["indexes"].extend(dict(**ref(table), **row) for row in rows)
    for table, expression in checks:
        meta["check_constraints"].append(dict(**ref(table), expression=expression))
    rls = {table: dict(enable=True, force=state == "forced") for table, state in model["rls"].items()}
    return meta, rls, exclusions
