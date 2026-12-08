.DEFAULT_GOAL := all

TOOLS_DIR ?= $(abspath ../../tools)
MACRO11 ?= $(TOOLS_DIR)/macro11
GENBLKRAM ?= $(TOOLS_DIR)/genblkram
DUMPOBJ ?= $(TOOLS_DIR)/dumpobj
BUILD_DIR := .rom-build

roms := m9312l-pdp2011 m9312h-pdp2011 m9312l-odt m9312h-odt
bootroms := $(addsuffix .vhd,$(roms))
objects := $(addprefix $(BUILD_DIR)/,$(addsuffix .obj,$(roms)))
listings := $(objects:.obj=.lst)
vtbr_objects := $(BUILD_DIR)/vtbr.obj $(BUILD_DIR)/vtbr.lst
unavailable := m9312l-minc.vhd m9312h-minc.vhd

.PHONY: all roms pdp2011 odt vtbr rebuild check clean help $(unavailable)
.SECONDARY: $(objects) $(listings) $(vtbr_objects)

all: roms
roms: $(bootroms)
pdp2011: m9312l-pdp2011.vhd m9312h-pdp2011.vhd
odt: m9312l-odt.vhd m9312h-odt.vhd
vtbr: vtbr.vhd

$(BUILD_DIR):
	mkdir -p "$@"

# Grouped outputs require GNU Make 4.3 or newer.
$(BUILD_DIR)/%.obj $(BUILD_DIR)/%.lst &: %.mac Makefile $(MACRO11) $(DUMPOBJ) | $(BUILD_DIR)
	@set -eu; \
	tmp=$$(mktemp -d "$(BUILD_DIR)/assemble.XXXXXX"); \
	trap 'rm -f "$$tmp"/*; rmdir "$$tmp"' EXIT HUP INT TERM; \
	"$(MACRO11)" "$<" -o "$$tmp/rom.obj" -l "$$tmp/rom.lst"; \
	"$(DUMPOBJ)" "$$tmp/rom.obj" > "$$tmp/rom.dump"; \
	case "$*" in m9312h-*) base=173000; size=512 ;; vtbr) base=0; size=8192 ;; *) base=165000; size=512 ;; esac; \
	awk -v base="$$base" -v size="$$size" '\
		function oct(s, n,i) { \
			n=0; for (i=1; i<=length(s); i++) n=n*8+substr(s,i,1); return n; \
		} \
		/^TEXT ADDR=/ { \
			split($$2,a,"="); split($$3,b,"="); records++; \
			if (oct(a[2]) < oct(base) || oct(a[2])+oct(b[2]) > oct(base)+size) { \
				print "Data outside " size "-byte window: " $$0 > "/dev/stderr"; exit 1; \
			} \
		} \
		END { if (!records) { print "No ROM data in object file" > "/dev/stderr"; exit 1; } } \
	' "$$tmp/rom.dump"; \
	mv "$$tmp/rom.obj" "$(BUILD_DIR)/$*.obj"; \
	mv "$$tmp/rom.lst" "$(BUILD_DIR)/$*.lst"

$(bootroms) vtbr.vhd: %.vhd: $(BUILD_DIR)/%.obj $(BUILD_DIR)/%.lst %.mem Makefile $(GENBLKRAM)
	@set -eu; \
	case "$*" in vtbr) blocks=256 ;; *) blocks=16 ;; esac; \
	tmp=$$(mktemp -d "$(BUILD_DIR)/generate.XXXXXX"); \
	trap 'rm -f "$$tmp"/*; rmdir "$$tmp"' EXIT HUP INT TERM; \
	"$(GENBLKRAM)" -s "$$blocks" -i "$<" > "$$tmp/arrays"; \
	sed "/INSERT/r $$tmp/arrays" "$*.mem" > "$$tmp/rendered"; \
	sed 's/[[:blank:]]*$$//' "$$tmp/rendered" > "$$tmp/rom.vhd"; \
	mv "$$tmp/rom.vhd" "$@"; \
	echo "Generated $@"

rebuild:
	$(MAKE) -B roms

check:
	sh ../../tests/run_boot_rom.sh
	sh ../../tests/run_rom_makefile.sh

$(unavailable):
	@echo "Cannot regenerate $@: required sources, templates, or fontconvert are missing from this checkout." >&2
	@exit 1

clean:
	rm -f $(objects) $(listings) $(vtbr_objects)
	@if test -d "$(BUILD_DIR)"; then rmdir "$(BUILD_DIR)"; fi

help:
	@printf '%s\n' \
		'make             Regenerate the four supported boot ROMs when inputs change' \
		'make pdp2011     Regenerate only the PDP2011 high/low ROMs' \
		'make odt         Regenerate only the ODT high/low ROMs' \
		'make vtbr        Regenerate vtbr.vhd (8 KB terminal microcode)' \
		'make rebuild     Force regeneration of all four supported boot ROMs' \
		'make check       Check ROM consistency, overflow rejection, and build failures' \
		'make clean       Remove .rom-build objects/listings; preserve VHDL and sources' \
		'Tools default to ../../tools; override TOOLS_DIR or individual tool paths.' \
		'MINC cannot be regenerated with the available inputs; vgafont.vhd is kept as checked in.'
