##
## Activate on channels using .chanset #channel +epicfreegames.
## Requires Eggdrop with the cron bind, curl on PATH, and Tcllib's json package.
## Set country and locale below to match your Epic Games Store region.

package require json

namespace eval ::epic {
    setudef flag epicfreegames

    set epicVersion 1.0.0
    set country US
    set locale en-US
    set storeUrl https://store.epicgames.com/free-games

    variable pendingChannels {}
    variable response ""

    bind cron - "0 19 * * 2" ::epic::scheduled
    bind pub - !epic ::epic::requested

    proc scheduled {minute hour day month weekday} {
        set targets {}
        foreach chan [channels] {
            if {[channel get $chan epicfreegames]} {
                lappend targets $chan
            }
        }
        if {[llength $targets] == 0} {
            putlog "epic-free-games.tcl: No enabled channels. Use .chanset #channel +epicfreegames to enable."
            return
        }
        fetch $targets
    }

    proc requested {nick uhost hand chan text} {
        if {[onchan $nick $chan] && [channel get $chan epicfreegames]} {
            fetch [list $chan]
        }
    }

    proc fetch {targets} {
        variable country
        variable locale
        variable pendingChannels
        variable response

        if {[llength $pendingChannels] != 0} {
            set pendingChannels [lsort -unique [concat $pendingChannels $targets]]
            return
        }

        # Read the promotions feed asynchronously so the bot can keep serving IRC.
        set url "https://store-site-backend-static.ak.epicgames.com/freeGamesPromotions?locale=$locale&country=$country&allowCountries=$country"
        set request [list | curl --silent --show-error --fail --max-time 10 --max-filesize 2097152 -- $url]
        if {[catch {open $request r} stream]} {
            putlog "epic-free-games.tcl: Could not start Epic lookup: $stream"
            return
        }

        set pendingChannels $targets
        set response ""
        fconfigure $stream -blocking 0 -encoding utf-8
        fileevent $stream readable [list ::epic::readPromotions $stream]
    }

    proc readPromotions {stream} {
        variable pendingChannels
        variable response
        variable storeUrl

        set readFailed [catch {append response [read $stream]} readError]
        if {!$readFailed && ![eof $stream]} {
            return
        }

        set targets $pendingChannels
        set pendingChannels {}
        fileevent $stream readable {}
        # A blocking close reports curl's exit status once its output reaches EOF.
        fconfigure $stream -blocking 1
        set fetchFailed [catch {close $stream} fetchError]
        if {$readFailed || $fetchFailed} {
            putlog "epic-free-games.tcl: Epic lookup failed: [expr {$readFailed ? $readError : $fetchError}]"
        } elseif {[catch {freeTitles $response [clock seconds]} titles]} {
            putlog "epic-free-games.tcl: Could not parse Epic promotions: $titles"
        } elseif {[llength $titles] == 0} {
            putlog "epic-free-games.tcl: No active free games found."
        } else {
            foreach chan $targets {
                if {[validchan $chan] && [channel get $chan epicfreegames]} {
                    foreach title $titles {
                        putquick "NOTICE $chan :\[EPIC WEEKLY GAME\] $title • $storeUrl"
                    }
                }
            }
        }
        set response ""
    }

    proc freeTitles {body now} {
        set catalog [json::json2dict $body]
        set titles {}
        foreach game [dict get $catalog data Catalog searchStore elements] {
            if {![dict exists $game promotions promotionalOffers] ||
                ![dict exists $game price totalPrice discountPrice] ||
                [dict get $game price totalPrice discountPrice] != 0} {
                continue
            }
            foreach group [dict get $game promotions promotionalOffers] {
                foreach offer [dict get $group promotionalOffers] {
                    if {[dict get $offer discountSetting discountPercentage] != 0} {
                        continue
                    }
                    set start [promotionTime [dict get $offer startDate]]
                    set end [promotionTime [dict get $offer endDate]]
                    if {$start <= $now && $now < $end} {
                        set title [string trim [regsub -all {[\x00-\x1f\x7f]} [dict get $game title] { }]]
                        if {$title ne "" && [lsearch -exact $titles $title] < 0} {
                            lappend titles $title
                        }
                    }
                }
            }
        }
        return $titles
    }

    proc promotionTime {timestamp} {
        set utc [regsub {\.[0-9]+Z$} $timestamp Z]
        return [clock scan $utc -format {%Y-%m-%dT%H:%M:%SZ} -gmt 1]
    }

    putlog "eggdrop-epic-free-games.tcl $epicVersion loaded!"
}
