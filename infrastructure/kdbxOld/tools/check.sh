#!/bin/sh
# Запуск только из профиля check. Каждый изменяющий данные сценарий изолирован.
set -u
ulimit -c 0 2>/dev/null || :
[ "${KDBX_VERIFY:-}" = 1 ] && [ -n "${KDBX_DATA:-}" ] && [ -d "$KDBX_DATA" ] || {
    echo 'KDBX_FAIL check profile required'
    exit 2
}
umask 077
root=$(mktemp -d "$KDBX_DATA/check-XXXXXX") || exit 2
export KX_LINE=0 QUDSPATH=''
ok=0
bad=0
skipped=0
failed=''
server=''
stop_server() {
    if [ -n "$server" ]; then
        kill "$server" 2>/dev/null || :
        wait "$server" 2>/dev/null || :
        server=''
    fi
}
trap 'stop_server' EXIT
trap 'exit 130' INT TERM
fail() {
    printf 'KDBX_FAIL %s\n' "$1"
    bad=$((bad+1))
    failed="$failed $1"
}
skip() {
    printf 'KDBX_SKIP %s (requires %s)\n' "$1" "$2"
    skipped=$((skipped+1))
}
# Пропускаем только сценарии с уже установленной поломкой обязательного модуля.
requires() {
    what=$1
    shift
    for requirement do
        case " $failed " in
            *" $requirement "*) skip "$what" "$requirement"; return 1 ;;
        esac
    done
    return 0
}
has_line() {
    while IFS= read -r line; do
        if [ "$line" = "$2" ]; then return 0; fi
    done < "$1"
    return 1
}
# Убираем строку лицензии из аварийного заголовка.
diagnostics() {
    while IFS= read -r line; do
        case "$line" in
            l64/*|*NONEXPIRE*|*'COMMUNITY #'*|*'@'*'.com '*) continue ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < "$1"
}
run_q() {
    if command -v timeout >/dev/null 2>&1; then
        timeout -k 5 180 q "$1" -q
    else
        q "$1" -q
    fi
}
# Код выхода и итоговая отметка обязательны одновременно.
run() {
    log="$root/$1.log"
    rc=0
    run_q "$2" </dev/null >"$log" 2>&1 || rc=$?
    if [ "$rc" = 0 ] && has_line "$log" "$3"; then
        printf 'KDBX_PASS %s\n' "$1"
        ok=$((ok+1))
        case "$1" in runtime|syntax) diagnostics "$log" ;; esac
        return 0
    fi
    fail "$1"
    printf 'exit=%s expected=%s\n' "$rc" "$3"
    diagnostics "$log"
    return 1
}
probe() {
    title=$1
    shift
    printf '%s\n' "$@" '-1 "KDBX_PROBE_OK";' 'exit 0;' >"$root/probe.q" || exit 2
    run "$title" "$root/probe.q" KDBX_PROBE_OK
}
fresh() {
    KDBX_DATA="$root/$1"
    mkdir "$KDBX_DATA" || exit 2
    export KDBX_DATA
}
finish() {
    printf 'KDBX_RESULT passed=%s failed=%s skipped=%s\n' "$ok" "$bad" "$skipped"
    if [ "$bad" -ne 0 ] || [ "$skipped" -ne 0 ]; then
        printf 'KDBX_FAILED%s\n' "$failed"
        exit 1
    fi
    echo KDBX_CHECK_OK
    exit 0
}

printf '%s\n' 'KDBX_PACKAGE 1.0.4'
fresh runtime
probe runtime '-1 "KDBX_RUNTIME ",(string .z.K)," ",string .z.k;' || finish
# Разбор всех выражений сохраняет ошибки, следующие за первой в том же файле.
KDBX_SOURCES=$(printf '%s ' *.q */*.q graphs/*/*.q)
KDBX_SOURCES=${KDBX_SOURCES% }
export KDBX_SOURCES
run syntax tools/syntax.q KDBX_SYNTAX_OK
cfg='\l settings.q'
schema='\l schema/catalog.q'
base='\l graphs/base/base.q'
swing='\l shared/swing.q'
markets='\l tools/markets.q'
probe settings "$cfg"
probe schema "$cfg" "$schema" '.sch.must[((5#`begin),10#`source_time)~{.sch.defs[x]`clock} each .sch.names;"time keys"];'
probe parts "$cfg" '\l storage/parts.q'
probe write '\l storage/write.q'
probe base "$base"
probe mtf '\l graphs/mtf/mtf.q'
probe swing "$swing"
probe geometry '\l graphs/geometry/geometry.q'
probe patterns '\l graphs/patterns/patterns.q'
probe plan '\l plan/execute.q'
probe events '\l control/events.q'
probe api '\l api.q'
probe ipc_handler '\l api.q' '\l control/ipc.q'

# Расчёты выполняются без записи. Ошибка одного графа не останавливает другой.
for pair in m1:1 m5:5 h1:60 h4:240 d1:480; do
    scale=${pair%:*}
    step=${pair#*:}
    requires "base_$scale" settings schema base || continue
    probe "base_$scale" "$cfg" "$schema" "$base" "$markets" \
        ".probe.c:.market.cal $step;" ".probe.t:.market.bars[$step;.probe.c];" \
        ".probe.r:.base.run[\`$scale;.probe.t;.probe.c;\`market\`rub\`underlying!(\`stock;1b;\`)];" \
        ".market.validate[\`$scale;\`base;count .probe.t;.probe.r];"
done
for market in stock futures; do
    requires "mtf_$market" settings schema base mtf || continue
    probe "mtf_$market" "$cfg" "$schema" "$base" '\l graphs/mtf/mtf.q' "$markets" ".market.check[\`$market];"
done
for graph in geometry patterns; do
    for scale in h4 d1; do
        requires "${graph}_$scale" settings schema base swing "$graph" || continue
        probe "${graph}_$scale" "$cfg" "$schema" "$base" "$swing" "\l graphs/$graph/$graph.q" \
            '\l tools/shapes.q' ".probe.shapes[\`$scale;\`$graph];"
    done
done
# Читаем имена таблиц из того же реестра, что и пакет.
seen=' '
n=0
if [ -r schema/fields.csv ]; then
    while IFS=, read -r name rest; do
        case "$name" in table|'') continue ;; *[!A-Za-z0-9_]*) fail bad_registry; break ;; esac
        case "$seen" in *" $name "*) continue ;; esac
        seen="$seen$name "
        n=$((n+1))
        export KDBX_TABLE="$name"
        if requires "disk_$name" settings schema parts write; then
            fresh "disk_$n"
            run "disk_$name" tools/disk.q KDBX_DISK_OK
        fi
        if requires "batch_$name" settings schema parts write plan events api ipc_handler; then
            fresh "batch_$n"
            run "batch_$name" tools/batch.q KDBX_BATCH_OK
        fi
    done < schema/fields.csv
fi
[ "$n" = 15 ] || fail table_count
fresh precision
requires precision settings schema parts write && run precision tools/precision.q KDBX_PRECISION_OK
fresh flow
requires flow settings schema parts write base mtf swing geometry patterns plan events api ipc_handler && run flow tools/check.q KDBX_FLOW_OK

# Два разных запуска start.q открывают одну временную базу. Порт не публикуется.
ipc() {
    export KDBX_PHASE="$1"
    logfile="$root/server-$1.log"
    : >"$logfile" || exit 2
    q start.q -p 25791 -q </dev/null >"$logfile" 2>&1 &
    server=$!
    attempts=0
    while kill -0 "$server" 2>/dev/null && [ "$attempts" -lt 100 ]; do
        if has_line "$logfile" KDBX_READY; then
            run "tcp_$1" tools/transport.q KDBX_IPC_OK
            code=$?
            if [ "$code" -ne 0 ]; then diagnostics "$logfile"; fi
            stop_server
            return "$code"
        fi
        sleep 0.1
        attempts=$((attempts+1))
    done
    fail "start_$1"
    diagnostics "$logfile"
    stop_server
    return 1
}
fresh lifecycle
if requires init settings schema parts write base mtf swing geometry patterns plan events api && run init init.q KDBX_INIT_OK; then
    if ipc write; then ipc read; else skip tcp_read tcp_write; fi
else
    skip tcp_write init
    skip tcp_read init
fi
finish
