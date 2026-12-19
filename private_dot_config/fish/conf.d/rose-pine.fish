# Only load on fish versions that support adaptive theme variants.
if status is-interactive; and type -q __fish_config_theme_choose
    fish_config theme choose rose-pine
end
