#!/usr/bin/env bash
# Graphite's greeting, at the top of every new terminal (kitty/bashrc): the name in block
# letters shaded from the shell's ink (#f4f4f5) down to its faint grey (#8e8e93), like the
# panes' gradient, then one quiet line in the faint grey: the name, the kernel and the uptime.
# Narrow windows get the name alone.

ink=(244 228 212 196 178 160)
cols=$(tput cols 2>/dev/null || echo 80)

logo=(
' ██████╗ ██████╗  █████╗ ██████╗ ██╗  ██╗██╗████████╗███████╗'
'██╔════╝ ██╔══██╗██╔══██╗██╔══██╗██║  ██║██║╚══██╔══╝██╔════╝'
'██║  ███╗██████╔╝███████║██████╔╝███████║██║   ██║   █████╗  '
'██║   ██║██╔══██╗██╔══██║██╔═══╝ ██╔══██║██║   ██║   ██╔══╝  '
'╚██████╔╝██║  ██║██║  ██║██║     ██║  ██║██║   ██║   ███████╗'
' ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝     ╚═╝  ╚═╝╚═╝   ╚═╝   ╚══════╝'
)

grey() { printf '\033[38;2;%d;%d;%dm' "$1" "$1" "$(( $1 + 1 ))"; }
faint=$'\033[38;2;142;142;147m'
reset=$'\033[0m'

kernel=$(uname -r)
up=$(uptime -p 2>/dev/null | sed 's/^up //')
info="${faint}Graphite OS  ·  Linux ${kernel%%-*}  ·  up ${up:-now}${reset}"

echo
if [ "$cols" -ge 64 ]; then
    for i in "${!logo[@]}"; do
        printf '  %s%s%s\n' "$(grey "${ink[$i]}")" "${logo[$i]}" "$reset"
    done
    echo
    printf '  %s\n' "$info"
else
    printf '  %sGraphite OS%s\n' "$(grey 244)" "$reset"
fi
echo
