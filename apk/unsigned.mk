# Run from the repository root with the qualified absolute host ICK path.
.PHONY: check-unsigned
check-unsigned:
	test -n "$(filter /%,$(ICK))"
	test -x "$(ICK)"
	mkdir -p build
	"$(ICK)" -std=gnu11 -fno-link-libatomic -Wall -Wextra -Werror -O2 apk/inspect_unsigned.c -o build/inspect-unsigned
	build/inspect-unsigned --self-test
