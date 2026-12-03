# .bashrc
: '
╒DRF═╾
╘══════╡BASHRC:
ᐳ ~/.bashrc
╼═╡ᖷ ᗐ ᔭ╞═════════════╛
'

#+ GLOBAL DEFS
	if [ -f /etc/bashrc ]; then
	    . /etc/bashrc
	fi
#-

#+ USER ENVIRONMENT
	if ! [[ "$PATH" =~ "$HOME/.local/bin:$HOME/bin:" ]]; then
	    PATH="$HOME/.local/bin:$HOME/bin:$PATH"
	fi
	export PATH

	#env variables
	export ICON_THEME=Tela-circle-manjaro-dark
	export XCURSOR_THEME=Maouzi
	export QT_QPA_PLATFORMTHEME=qt5ct
#-

#+ ALIASES
	alias ccl="clear && fastfetch"
	alias ls="ls -a"
#-

#+ CONFIG MODULES
	if [ -d ~/.bashrc.d ]; then
	    for rc in ~/.bashrc.d/*; do
	        if [ -f "$rc" ]; then
	            . "$rc"
	        fi
	    done
	fi

	unset rc
#-

#+ FZF
	#CTRL+T = fzf select
	#CTRL+R = fzf history
	#CTRL+C = fzf cd
	eval "$(fzf --bash)"

	# default options
	FZF_DEFAULT_OPTS="--layout=reverse --border=bold --border=rounded --margin=3% --color=dark --style=full"
#-

#+ STARTUP
	fastfetch
#-
