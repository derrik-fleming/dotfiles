if status is-interactive; and type -q fzf
    # Use the terminal palette for Ctrl-R without changing other fzf pickers.
    set -q FZF_CTRL_R_OPTS; or set -gx FZF_CTRL_R_OPTS '--color=base16'
    fzf --fish 2>/dev/null | source
    if test $pipestatus[1] -ne 0
        # Older distro packages provide an autoloadable function instead.
        if type -q fzf_key_bindings
            fzf_key_bindings
        end
    end
end
