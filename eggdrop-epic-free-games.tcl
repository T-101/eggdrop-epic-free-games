##
##  activate on channels using .chanset #channel +epicfreegames
##
##	Use at own risk.
##
##
##	Version history:
##		1.0.0	-	Initial release

namespace eval ::epic {
    setudef flag epicfreegames

    set epicVersion 1.0.0

    bind time - "0 19 * * 2" ::epic::announce
    bind pub - !epic ::epic::announce

    proc announce { args } {

        foreach channel_item [channels] {
            if {[channel get $channel_item epicfreegames]} {
                lappend channel_list $channel_item
            }
        }

        if {![info exists channel_list]} {
            putlog "epic-free-games.tcl: No channels active. Please use .chanset #channel +epicfreegames to enable"
            return
        }

        # parse html at https://store.epicgames.com/free-games

        set output "[Name of the game] - https://store.epicgames.com/free-games"

        if {[string index [lindex $args 3] 0] == "#"} {
            # called via command
            set nick [lindex $args 2]
            set channel [lindex $args 3]
            if {![onchan $nick $channel]} { return }

            foreach channel_item $channel_list {
                if {[string tolower $channel_item] == [string tolower $channel] && [channel get $channel epic-free-games]} {
                    putquick "NOTICE $channel :$output"
                }
            }
        } else {
            # called via cron
            foreach channel_item $channel_list {
                putquick "NOTICE $channel_item :$output"
            }
        }
    }

    putlog "eggdrop-epic-free-games.tcl $epicVersion loaded!"
}
