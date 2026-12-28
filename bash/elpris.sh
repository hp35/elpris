#!/bin/bash
#
# Bash script for fetching, analyzing and presenting the daily price of
# electricity in Sweden, using the open API at
# https://www.elprisetjustnu.se/elpris-api.
#
# Syntax for fetching the price via the API:
#   https://www.elprisetjustnu.se/api/v1/prices/[YEAR]/[MONTH]-[DAY]_[ZONE].json
#
# where:
#
#     Variable    Description                               Example
#     YEAR        Alla fyra siffror                            2025
#     MONTH       Always two digits, with leading zero           03
#     DAY         Always two digits, with leading zero           03
#     ZONE SE1 = Luleå / Norra Sverige
#          SE2 = Sundsvall / Norra Mellansverige
#          SE3 = Gotland / Stockholm / Södra Mellansverige
#          SE4 = Malmö / Södra Sverige                          SE3
#
# As an example, to fetch today's spot price of electricity at Gotland, Sweden
# (April 20, 2025, zone SE3), simply use the call
#
#        GET https://www.elprisetjustnu.se/api/v1/prices/2025/04-20_SE3.json
#
#     Copyright (C) 2024, Fredrik Jonsson
#
#     This program is free software: you can redistribute it and/or modify
#     it under the terms of the GNU General Public License as published by
#     the Free Software Foundation, either version 3 of the License, or
#     (at your option) any later version.
#
#     This program is distributed in the hope that it will be useful,
#     but WITHOUT ANY WARRANTY; without even the implied warranty of
#     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
#     GNU General Public License for more details.
#
#     You should have received a copy of the GNU General Public License
#     along with this program.  If not, see <https://www.gnu.org/licenses/>.
#

#
# We make sure that the correct Unicode settings are applied in case that the
# "Fancy Box" option is specified, using the box-drawing Unicode character set.
# (This should in any case be the default setting in your terminal.)
#
export LANG=en_US.UTF-8
export LC_ALL=en_US.UTF-8

#
# Dependencies to other programs.
#
CURL=curl     # Transfer a URL
JQ=jq         # Command-line JSON processor
AWK=awk       # For text processing

#
# Default initialization of variables and specification of the access point
# of the API to elprisetjustnu.se. If options for the zone and/or date is
# passed to the script as command-line options, then the API variable is
# changed accordingly before fetching of data.
#
ZONE="SE3"              # By default, use zone SE3
YEAR=$( date '+%Y' )    # By default, use current year
MONTH=$( date '+%m' )   # By default, use current month
DAY=$( date '+%d' )     # By default, use current day
HOUR=$( date '+%H' )    # By default, use current hour
MINUTE=$( date '+%M' )  # By default, use current minute
URL="https://www.elprisetjustnu.se"
API="api/v1/prices/"$YEAR"/"$MONTH"-"$DAY"_"$ZONE".json"
OUTDIR="/tmp/"    # By default, use /tmp/ as directory for file output
CLEANMODE="true"  # By default, do not generate files of price data
HOURMODE="true"   # By default, use hourly mode, presenting mean and deviations
FANCYBOX="true"   # By default, make use of box drawing Unicode characters

#
# Color definitions.
#
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
PINK='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[0;37m'
BRIGHTWHITE='\033[0;97m'
GRAY='\033[1;33m'
NC='\033[0m' # No Color

#
# Definitions of the GRAPHWIDTH, which states how many characters the
# presented graph should occupy in the terminal window, and BREAKPOINT,
# which states the relative limit of price above which the mean price
# points in the graph should be coloured in red instead of white.
#
GRAPHWIDTH=40
BREAKPOINT=0.80

#
# Function for the generation of the current date as a nicely formatted string.
#
get_formatted_date() {
    #
    # Get parts of the date.
    #
    local month=$(date -u +"%B")
    local day=$(date -u +"%-d")
    local weekday=$(date -u +"%A")
    local year=$(date -u +"%Y")

    #
    # Determine suffix.
    #
    local suffix
    if [[ $day -eq 1 || $day -eq 21 || $day -eq 31 ]]; then
        suffix="st"
    elif [[ $day -eq 2 || $day -eq 22 ]]; then
        suffix="nd"
    elif [[ $day -eq 3 || $day -eq 23 ]]; then
        suffix="rd"
    else
        suffix="th"
    fi

    #
    # Return formatted string.
    #
    echo "${month} ${day}:${suffix} (${weekday}), ${year}"
}

#
# Function for the displaying of the GPLv3 licensing information.
#
function License()
{
  echo ""
  echo "   Copyright (C) 2025 under Gnu General Public License (GPLv3),"
  echo "   Fredrik Jonsson."
  echo ""
  echo "   This program is free software: you can redistribute it and/or"
  echo "   modify it under the terms of the GNU General Public License as"
  echo "   published by the Free Software Foundation, either version 3 of"
  echo "   the License, or (at your option) any later version."
  echo ""
  echo "   This program is distributed in the hope that it will be useful,"
  echo "   but WITHOUT ANY WARRANTY; without even the implied warranty of"
  echo "   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the"
  echo "   GNU General Public License for more details."
  echo ""
  echo "   You should have received a copy of the GNU General Public License"
  echo "   along with this program. If not, see <https://www.gnu.org/licenses/>."
  echo ""
}

#
# Function for the displaying of a help message on the usage of the program.
#
function Help()
{
  echo "The ELPRIS script fetches the spot price of electricity in Scandinavia"
  echo "via the API to https://www.elprisetjustnu.se/. In addition to merely"
  echo "displaying the captured data, the ELPRIS script also saved it to a"
  echo "JSON and CSV file, with naming convention data-ZONE-DATE.json and"
  echo "data-ZONE-DATE.csv, respectively."
  echo ""
  echo "Source code for the script is publicly available under Gnu General"
  echo "Public License (GPLv3), at GitHub repo https://github.com/hp35/elpris"
  echo ""
  echo "Syntax: $0 [-h|-g|-z <zone>|-d <date>|-o <dir>|-c|-q|-b <break>]"
  echo "                    [tomorrow]"
  echo "options:"
  echo " tomorrow    Rather than displaying the price for electricity as of"
  echo "             today, instead parse and display the prices for tomorrow."
  echo "             This option cannot be combined with the -d option, as"
  echo "             they potentially would be in conflict. Just consider the"
  echo "             'today' option as a simple way of calling the ELPRIS"
  echo "             script for next-day data."
  echo " -h          Print this Help."
  echo " -g          Print the GPL license notification."
  echo " -z <zone>   Specify the zone for the spot price to be fetched, where"
  echo "             <zone> is any of:"
  echo "                   SE1 = Luleå / Norra Sverige"
  echo "                   SE2 = Sundsvall / Norra Mellansverige"
  echo "                   SE3 = Gotland / Stockholm / Södra Mellansverige"
  echo "                   SE4 = Malmö / Södra Sverige"
  echo "             If the -z option is omitted, then SE3 will be used as"
  echo "             default. Example: 'elpris -z SE1'"
  echo " -d <date>   Specify the date for the spot price to be fetched, where"
  echo "             <date> is specified as YYYYMMDD. If the -d option is"
  echo "             omitted, then the current date will be used as default."
  echo "             Example: 'elpris -d 20250421'"
  echo " -o <dir>    Specify the output directory <dir> to which the ELPRIS"
  echo "             script should save the fetched raw data as well as the"
  echo "             standard text file summaries generated from it. If the"
  echo "             -o option is omitted, then the current directory will be"
  echo "             used for the default storage. If you wish a clean"
  echo "             execution without any remaining files, use the -c option"
  echo "             described below. Example: 'elpris -o ~/elpris/log/'"
  echo " -c          Clean execution of the ELPRIS script, with only terminal"
  echo "             output and no generated files left behind. This option"
  echo "             overrides any setting specified by the -o option."
  echo "             Example: 'elpris -c'"
  echo " -q          Display quarterly rates (every 15 minutes) instead of the"
  echo "             default hourly rates. Example: 'elpris -t'"
  echo " -b <break>  Define the relative limit (breakpoint) <break> of price"
  echo "             above which the mean price points in the graph should be"
  echo "             coloured in red instead of white. The relative limit <bpt>"
  echo "             should be stated as a regular decimal number between 0.0"
  echo "             and 1.0.  Example: 'elpris -b 0.65', to have all mean"
  echo "             values above 65% between the daily lowest and highest"
  echo "             price marked in red."
  echo " -f          Toggle the 'Fancy Box' option, using the box-drawing"
  echo "             characters of Unicode for the display of the tables."
  echo "             Default: on/true."
}

#
# Print vertically oriented separator lines, either in Unicode (with the
# default "fancy box" printing, or simply in ASCII as a line of dashes.
#
function PrintLineSeparator()
{
    local count=${1:-77}
    if [[ "$FANCYBOX" == "true" ]]; then
        if [[ $1 == "top" ]]; then          # '┌──────────────────────────┐'
            printf '\u250C'
            printf '%.0s\u2500' {1..76}
            printf '\u2510\n'
        elif [[ $1 == "mid" ]]; then        # '├──────────────────────────┤'
            printf '\u251C'
            printf '%.0s\u2500' {1..76}
            printf '\u2524\n'
        elif [[ $1 == "midcross" ]]; then   # '├────────────┼─────────────┤'
            printf '\u251C'
            printf '%.0s\u2500' {1..34}
            printf '\u253C'
            printf '%.0s\u2500' {1..41}
            printf '\u2524\n'
        elif [[ $1 == "midtee" ]]; then     # '├────────────┬─────────────┤'
            printf '\u251C'
            printf '%.0s\u2500' {1..34}
            printf '\u252C'
            printf '%.0s\u2500' {1..41}
            printf '\u2524\n'
        elif [[ $1 == "midinvtee" ]]; then  # '└────────────┴─────────────┘'
            printf '\u2514'
            printf '%.0s\u2500' {1..34}
            printf '\u2534'
            printf '%.0s\u2500' {1..41}
            printf '\u2518\n'
        elif [[ $1 == "bot" ]]; then        # '└──────────────────────────┘'
            printf '\u2514'
            printf '%.0s\u2500' {1..76}
            printf '\u2518\n'
        else                                # '────────────────────────────'
            printf '%.0s\u2500' {1..77}
            printf '\n'
        fi
    else
        printf '%*s\n' "$count" '' | tr ' ' '-'
    fi
}

#
# Print a simple table of all box-drawing Unicode characters.
#
print_box_drawing_table() {
    local start=0x2500
    local end=0x257F
    local cols=8
    local count=0
    if [[ "$FANCYBOX" == "true" ]]; then
        for ((code=start; code<=end; code++)); do
            $AWK -v cd="$code" 'BEGIN { printf "%c", cd }'
            printf "(U+%04X) " "$code"
            ((count++))
            if ((count % cols == 0)); then
                echo
            fi
        done
    else
        for ((code=start; code<=end; code++)); do
            #
            # First, we print the Unicode character without hassle to
            # a string, and then use the standard 'printf' to print
            # the code label as such.
            #
            printf '%b' "\\u$(printf '%04X' "$code")"
            printf "(U+%04X) " "$code"
            ((count++))
            if ((count % cols == 0)); then
                echo
            fi
        done
    fi
    if ((count % cols != 0)); then
        echo
    fi
}

#
# Function for the fetching of spot price using the specified API.
#
function FetchSpotPrice()
{
    API="api/v1/prices/"$YEAR"/"$MONTH"-"$DAY"_"$ZONE".json"
    FETCHURL=$URL/$API
    FILENAME="${OUTDIR%/}/data-$ZONE-$YEAR$MONTH$DAY"
    DATE=$YEAR/$MONTH/$DAY
    data="$($CURL -sSf "$FETCHURL")" || {
        echo "Warning: Failed to fetch data from $FETCHURL" >&2
        echo "Warning: Please check the specified date '$DATE'" >&2
        echo "Warning: Maybe the data has not been released yet?" >&2
        exit 1
    }
    if [ -z "$data" ]; then
        echo "Warning: No data received from $FETCHURL" >&2
        echo "Warning: Please check the specified date '$DATE'" >&2
        echo "Warning: Maybe the data has not been released yet?" >&2
        exit 1
    fi
    echo "$data" | $JQ '.' > "$FILENAME.json"

    #
    # Convert and save the fetched JSON data as a regular CSV file. This
    # stage is omitted whenever the script is operating in "clean" mode.
    #
    if [ "$CLEANMODE" != "true" ]; then
        $JQ --raw-output '
            ["time_start", "time_end", "SEK_per_kWh", "EUR_per_kWh", "EXR"],
              (.[] | [
                 .time_start,
                 .time_end,
                 (.SEK_per_kWh | tostring),
                 (.EUR_per_kWh | tostring),
                 (.EXR | tostring)
              ])
           | @csv
           ' "$FILENAME.json" > "$FILENAME.csv"
        echo "Spot prices in JSON format saved to $FILENAME.json"
        echo "Spot prices in CSV format saved to $FILENAME.csv"
    fi

    #
    # If data was properly fetched, then start with generating the header
    # of the table of data.
    #
    if [[ "$FANCYBOX" == "true" ]]; then
        PrintLineSeparator "top"
        printf '\u2502'   # '│', Unicode vertical bar
        printf '%-43.43s' "Spot price at quarterly rate for zone $ZONE, "
        printf '%-33.33s' "$(date -u)."
        printf '\u2502\n'   # '│', Unicode vertical bar
        PrintLineSeparator "mid"
    else
        PrintLineSeparator
        echo "Spot price at quarterly rate for zone $ZONE, `date -u`."
        PrintLineSeparator
    fi
    return 0
}

#
# Function for the extraction of the lowest and highest SEK/kWh during the
# fetched time interval. We do this by first parsing the raw data for the
# lowest and highest price, followed by conversion of timestamps from UTC
# to local time.
#
function ExtractMinMax()
{
    min=$($JQ --raw-output '
            min_by(.SEK_per_kWh) | "\(.time_start) \(.SEK_per_kWh)"
         ' "$FILENAME.json")
    max=$($JQ --raw-output '
            max_by(.SEK_per_kWh) | "\(.time_start) \(.SEK_per_kWh)"
         ' "$FILENAME.json")
    read time_min price_min <<< "$min"
    read time_max price_max <<< "$max"
    price_min=$($AWK "BEGIN { printf \"%.1f\", ($price_min) * 100 }")
    price_max=$($AWK "BEGIN { printf \"%.1f\", ($price_max) * 100 }")
    time_min_local=$(date -d "$time_min" +"%H:%M")
    time_max_local=$(date -d "$time_max" +"%H:%M")
    if [[ "$FANCYBOX" == "true" ]]; then
        printf '\u2502'   # '│', Unicode vertical bar
        printf "🔺 Highest (at %s): %6s %-47s" $time_max_local \
                       $price_max "öre/kWh"
        printf '\u2502\n'   # '│', Unicode vertical bar
        printf '\u2502'   # '│', Unicode vertical bar
        printf "🔻 Lowest  (at %s): %6s %-47s" $time_min_local \
                       $price_min "öre/kWh"
        printf '\u2502\n'   # '│', Unicode vertical bar
        PrintLineSeparator "midtee"
    else
        printf "🔺 Highest (at %s): %6s öre/kWh\n" $time_max_local $price_max
        printf "🔻 Lowest  (at %s): %6s öre/kWh\n" $time_min_local $price_min
        PrintLineSeparator
    fi
}

#
# Function for the extraction and formatting of spot price data, including
# the generation of a basic header.
#
function DisplaySpotPrices()
{
    if [ "$HOURMODE" = "false" ]; then

        #
        # Display the price per kWh at a quarterly rate, for every 15 minutes.
        # The quarterly rate was introduced in Sweden on October 1, 2023.
        #
        if [[ "$FANCYBOX" == "true" ]]; then
            printf '\u2502'   # '│', Unicode vertical bar
            printf "%-21s %12s" "Time (start)" "Öre/kWh"
            printf "%-1s" " "
            printf '\u2502'   # '│', Unicode vertical bar
            printf '\u21E0'   # '⇠', Unicode left arrow
            printf "%-22s %16s" "min" "max"
            printf '\u21E2'   # '⇢', Unicode right arrow
            printf '\u2502\n' # '│', Unicode vertical bar
            PrintLineSeparator "midcross"
        else
            printf "%-23s %-6s " "Time (start)" "Öre/kWh"
            printf "%-23s %21s\n" "  |min" "max|"
            PrintLineSeparator
        fi

        paste <(
            $JQ --raw-output '.[].time_start' "$FILENAME.json" | \
                date -f - +"%Y-%m-%d %H:%M:%S"
        ) <(
            $JQ --raw-output '.[].SEK_per_kWh' "$FILENAME.json"
        ) | $AWK -F'\t' \
            -v graphwidth="$GRAPHWIDTH" \
            -v price_min="$price_min" \
            -v price_max="$price_max" \
            -v fancy="$FANCYBOX" \
            -v bar="$(printf '\u2502')" '
            BEGIN {
                span = price_max - price_min
            }
            {
                local_time = $1
                ore_s = sprintf("%.1f", $2 * 100)
                ore = ore_s + 0
                if (span == 0) {
                    n = 0
                } else {
                    n = int(graphwidth * (ore - price_min) / span)
                }
                nc = graphwidth - n
                graph = ""
                for (k = 1; k <= n; k++) graph = graph ":"
                graph = graph "|"
                for (k = 1; k <= nc; k++) graph = graph " "
                if (fancy == "true") {
                    printf "%s%-21s %11s %s%s%s\n", \
                        bar, local_time, ore_s, bar, graph, bar
                } else {
                    printf "%-22s %8s %3c%s|\n", \
                        local_time, ore_s, "|", graph
                }
            }
        '

    elif [ "$HOURMODE" = "true" ]; then

        #
        # Display the price per kWh at an hourly rate, for every 60 minutes.
        #
        if [[ "$FANCYBOX" == "true" ]]; then
            printf '\u2502'   # '│', Unicode vertical bar
            printf "%-18s %16s " "Time (start)" "Öre/kWh (p±Δp)"
            printf '\u2502'   # '│', Unicode vertical bar
            printf '\u21E0'   # '⇠', Unicode left arrow
            printf "%-14s%25s" "min ($price_min)" "($price_max) max"
            printf '\u21E2'   # '⇢', Unicode right arrow
            printf '\u2502\n' # '│', Unicode vertical bar
            PrintLineSeparator "midcross"
        else
            printf "%-22s %8s" "Time (start)" "Öre/kWh"
            printf "%-25s %21s\n" "    |min" "max|"
            PrintLineSeparator
        fi

        #
        # Aggregate per hour: mean, min, max, and render all rows in a single
        # AWK pass to avoid per-row process spawning overhead.
        #
        $JQ --raw-output '
            group_by(.time_start[0:13])[] |
                {
                    hour: .[0].time_start[0:13],
                    mean: (map(.SEK_per_kWh) | add / length),
                    min:  (map(.SEK_per_kWh) | min),
                    max:  (map(.SEK_per_kWh) | max)
                } |
                "\(.hour) \(.mean) \(.min) \(.max)"
            ' "$FILENAME.json" | $AWK \
            -v graphwidth="$GRAPHWIDTH" \
            -v price_min="$price_min" \
            -v price_max="$price_max" \
            -v breakpoint="$BREAKPOINT" \
            -v fancy="$FANCYBOX" \
            -v bar="$(printf '\u2502')" \
            -v red="$(printf "$RED")" \
            -v yellow="$(printf "$YELLOW")" \
            -v blue="$(printf "$BLUE")" \
            -v white="$(printf "$WHITE")" \
            -v brightwhite="$(printf "$BRIGHTWHITE")" \
            -v nc="$(printf "$NC")" '
            BEGIN {
                span = price_max - price_min
                bp = sprintf("%1.2f", breakpoint * span) + 0
            }
            {
                hour = $1
                local_hour = substr(hour, 1, 10) " " substr(hour, 12, 2) ":00:00"
                mean_s = sprintf("%.1f", $2 * 100)
                min_s  = sprintf("%.1f", $3 * 100)
                max_s  = sprintf("%.1f", $4 * 100)
                mean_ore = mean_s + 0
                min_ore  = min_s + 0
                max_ore  = max_s + 0
                dore_s = sprintf("%.1f", (max_ore - min_ore) / 2.0)

                if (span == 0) {
                    pos_mean = 0; pos_min = 0; pos_max = 0
                } else {
                    pos_mean = int(graphwidth * (mean_ore - price_min) / span)
                    pos_min  = int(graphwidth * (min_ore  - price_min) / span)
                    pos_max  = int(graphwidth * (max_ore  - price_min) / span)
                }

                is_high = (bp < mean_ore)
                if (fancy == "true") {
                    if (is_high) {
                        printf "%s%-19s %s%6s ± %4s%s %s", \
                            bar, local_hour, blue, mean_s, dore_s, nc, bar
                    } else {
                        printf "%s%-19s %6s ± %4s %s", \
                            bar, local_hour, mean_s, dore_s, bar
                    }
                } else {
                    if (is_high) {
                        printf "%-19s %s%6s ± %4s%s |", \
                            local_hour, yellow, mean_s, dore_s, nc
                    } else {
                        printf "%-19s %6s ± %4s |", \
                            local_hour, mean_s, dore_s
                    }
                }

                graph = ""
                for (i = 0; i <= graphwidth; i++) {
                    if (i == pos_mean) {
                        graph = graph (is_high ? red "*" nc : brightwhite "*" nc)
                    } else if (i == pos_min || i == pos_max) {
                        graph = graph white "|" nc
                    } else if (pos_min < i && i < pos_max) {
                        graph = graph white "-" nc
                    } else {
                        graph = graph " "
                    }
                }
                if (fancy == "true") {
                    printf "%s%s\n", graph, bar
                } else {
                    printf "%s|\n", graph
                }
            }
        '

    fi

    #
    # Bottom line, in fancy (Unicode) or regular (ASCII) mode.
    #
    if [[ "$FANCYBOX" == "true" ]]; then
        PrintLineSeparator "midinvtee"
    else
        PrintLineSeparator
    fi
}

#
# Function for the saving of a somewhat more readable summary of the
# daily spot prices.
#
function SaveSpotPrices()
{
    #
    # If clean mode of operation has been specified, then skip saving
    # the spot prices to file, and only let the script display the
    # summary in the terminal output.
    #
    if [ "$CLEANMODE" = "true" ]; then
        return
    fi

    #
    # We generate human-readable textfiles containing summaries in two
    # different forms: A short brief list with minimum, maximum and hourly
    # rates, and a similar one in which we also include a simple ASCII graph
    # illustrating the daily evolution of the price between its minimum and
    # maximum.
    #
    declare -a arr=("graph" "nograph")
    for typ in "${arr[@]}"
    do
        if [[ "$typ" == "graph" ]] ; then
            OUTFILE="${OUTDIR%/}/sum-$ZONE-$YEAR$MONTH$DAY-graph".txt
        elif [[ "$typ" == "nograph" ]] ; then
            OUTFILE="${OUTDIR%/}/sum-$ZONE-$YEAR$MONTH$DAY".txt
        else
            echo "Unrecognized summary type $typ"
            exit 1
        fi
        formatted_date=$(get_formatted_date)
        echo "Saving summary for $formatted_date to $OUTFILE"

        if [[ "$typ" == "graph" ]] ; then
             PrintLineSeparator > $OUTFILE
             echo "Summary for $formatted_date." >> $OUTFILE
             echo "🔻 Lowest (at $time_min_local): ${price_min} öre/kWh"\
                                                                   >>$OUTFILE
             echo "🔺 Highest (at $time_max_local): ${price_max} öre/kWh"\
                                                                   >>$OUTFILE
             PrintLineSeparator >> $OUTFILE
             printf "%-22s %8s" "Time (start)" "Öre/kWh">>$OUTFILE
             printf "%-25s %21s\n" "    |min" "max|">>$OUTFILE
             PrintLineSeparator >> $OUTFILE
        elif [[ "$typ" == "nograph" ]] ; then
            PrintLineSeparator 32 > $OUTFILE
            echo "$formatted_date.">>$OUTFILE
            echo "🔻 Lowest ($time_min_local): ${price_min} öre/kWh">>$OUTFILE
            echo "🔺 Highest ($time_max_local): ${price_max} öre/kWh">>$OUTFILE
            PrintLineSeparator 32 >> $OUTFILE
            printf "%-22s %8s\n" "Time (start)" "Öre/kWh">>$OUTFILE
            PrintLineSeparator 32 >> $OUTFILE
        fi

        if [ "$HOURMODE" = "false" ]; then
            paste <(
                $JQ --raw-output '.[].time_start' "$FILENAME.json" | \
                    date -f - +"%Y-%m-%d %H:%M:%S"
            ) <(
                $JQ --raw-output '.[].SEK_per_kWh' "$FILENAME.json"
            ) | $AWK -F'\t' \
                -v graphwidth="$GRAPHWIDTH" \
                -v price_min="$price_min" \
                -v price_max="$price_max" \
                -v typ="$typ" '
                BEGIN {
                    span = price_max - price_min
                }
                {
                    local_time = $1
                    ore_s = sprintf("%.1f", $2 * 100)
                    ore = ore_s + 0
                    if (typ == "graph") {
                        if (span == 0) {
                            n = 0
                        } else {
                            n = int(graphwidth * (ore - price_min) / span)
                        }
                        nc = graphwidth - n
                        graph = ""
                        for (k = 1; k <= n; k++) graph = graph " "
                        graph = graph "|"
                        for (k = 1; k <= nc; k++) graph = graph " "
                        printf "%-22s %8s %3c%s|\n", \
                            local_time, ore_s, "|", graph
                    } else if (typ == "nograph") {
                        printf "%-22s %8s\n", local_time, ore_s
                    }
                }
            ' >> "$OUTFILE"

        elif [ "$HOURMODE" = "true" ]; then

            $JQ --raw-output '
                group_by(.time_start[0:13])[] |
                {
                    hour: .[0].time_start[0:13],
                    mean: (map(.SEK_per_kWh) | add / length),
                    min:  (map(.SEK_per_kWh) | min),
                    max:  (map(.SEK_per_kWh) | max)
                } |
                "\(.hour) \(.mean) \(.min) \(.max)"
            ' "$FILENAME.json" | $AWK \
                -v graphwidth="$GRAPHWIDTH" \
                -v price_min="$price_min" \
                -v price_max="$price_max" '
                BEGIN {
                    span = price_max - price_min
                }
                {
                    local_hour = substr($1, 12, 2) ":00"
                    mean_s = sprintf("%.1f", $2 * 100)
                    min_s  = sprintf("%.1f", $3 * 100)
                    max_s  = sprintf("%.1f", $4 * 100)
                    mean_ore = mean_s + 0
                    min_ore  = min_s + 0
                    max_ore  = max_s + 0
                    if (span == 0) {
                        pos_mean = 0; pos_min = 0; pos_max = 0
                    } else {
                        pos_mean = int(graphwidth * (mean_ore - price_min) / span)
                        pos_min  = int(graphwidth * (min_ore  - price_min) / span)
                        pos_max  = int(graphwidth * (max_ore  - price_min) / span)
                    }
                    graph = ""
                    for (i = 0; i <= graphwidth; i++) {
                        if (i == pos_mean || i == pos_min || i == pos_max) {
                            graph = graph "|"
                        } else {
                            graph = graph " "
                        }
                    }
                    printf "%-16s %10s  |%s|\n", local_hour, mean_s, graph
                }
            ' >> "$OUTFILE"

        else
            echo "Unknown option for -t"
        fi
        if [[ "$typ" == "graph" ]] ; then
             PrintLineSeparator >> $OUTFILE
        elif [[ "$typ" == "nograph" ]] ; then
             PrintLineSeparator 32 >> $OUTFILE
        fi

    done
}

#
# Function for cleanup of any remaining files, in case clean mode of
# operation has been specified.
#
function CleanUp()
{
    if [ "$CLEANMODE" = "true" ]; then
        rm $FILENAME.json
        return
    fi
}

#
# Handle the optional positional argument "tomorrow".  Remove it before
# getopts so that it can be placed before or after the regular options.
#
TOMORROW="false"
DATE_OPTION="false"
ARGS=()
for arg in "$@"; do
    if [[ "$arg" == "tomorrow" ]]; then
        if [[ "$TOMORROW" == "true" ]]; then
            echo "Error: 'tomorrow' may only be specified once." >&2
            exit 1
        fi
        TOMORROW="true"
    else
        ARGS+=("$arg")
    fi
done
set -- "${ARGS[@]}"

#
# Parse any present command-line options.
#
while getopts ":hgz:d:o:cqb:f" option; do
  case $option in
     h) # Display help message
        Help
        exit;;
     g) # Display license message
        License
        exit;;
     z) # Get zone (SE1|SE2|SE3|SE4) for data to fetch
        ZONE=$OPTARG
        echo "Zone specified to $ZONE.";;
     d) # Get date (YYYYMMDD) for data to fetch
        DATETIME=$OPTARG
        if [[
           $DATETIME =~ ^([[:digit:]]{4})([[:digit:]]{2})([[:digit:]]{2})
        ]]; then
           YEAR="${BASH_REMATCH[1]}"
           MONTH="${BASH_REMATCH[2]}"
           DAY="${BASH_REMATCH[3]}"
        fi
        echo "Date specified to $YEAR/$MONTH/$DAY.";;
     o) # Specify output directory for the data and summary files
        OUTDIR=$OPTARG
        CLEANMODE="false"
        echo "Output directory specified to $OUTDIR.";;
     c) # Specify clean operation with no files left behind
        CLEANMODE="true";;
     q) # Specify quarterly mode, displaying the spot prize in quarterly rate
        HOURMODE="false"
        echo "Operating in quarterly mode.";;
     b) # Specify relative breakpoint above which prices will be tagged in red
        BREAKPOINT=$OPTARG
        echo "Relative breakpoint specified to $BREAKPOINT.";;
     f) # Toggle the FANCY box setting for using Unicode box-drawing characters
        if [[ "$FANCYBOX" == "true" ]]; then
           FANCYBOX="false"
        else
           FANCYBOX="true"
        fi
        echo "Toggled fancy box display; now set to $FANCYBOX.";;
     \?) # Invalid option
        echo "Error: Invalid option"
        Help
        exit;;
   esac
done
shift "$((OPTIND - 1))"

#
# Reject unrecognized positional arguments and conflicting date selectors.
#
if [[ $# -gt 0 ]]; then
    echo "Error: Unrecognized argument: $1" >&2
    Help
    exit 1
fi

if [[ "$TOMORROW" == "true" ]]; then
    if [[ "$DATE_OPTION" == "true" ]]; then
        echo "Error: 'tomorrow' cannot be combined with the -d option." >&2
        exit 1
    fi
    YEAR=$(date -d "tomorrow" '+%Y')
    MONTH=$(date -d "tomorrow" '+%m')
    DAY=$(date -d "tomorrow" '+%d')
    echo "Date specified to $YEAR/$MONTH/$DAY (tomorrow)."
fi

#
# The 'main()' of the ELPRIS script. This is where we start as well as end.
#
FetchSpotPrice
ExtractMinMax
DisplaySpotPrices
SaveSpotPrices
CleanUp
