BLOOD ?= blood
ICON ?= stack
SOURCES := $(filter-out app/svg_sources.blood,$(wildcard app/*.blood)) app/svg_sources.blood workspace.blood

.PHONY: all setup run test check dev desktop remove-desktop package check-package
all: blooddisk

setup: pkg/.blooddisk-generated app/svg_sources.blood

app/svg_sources.blood: tools/pack-icons $(wildcard assets/lucide/*.svg assets/marks/*.svg)
	./tools/pack-icons

pkg/.blooddisk-generated: tools/prepare tools/prepare-linux tools/linux-input.patch tools/resize.patch tools/package.blood tools/package.lock
	./tools/prepare

blooddisk: $(SOURCES) pkg/.blooddisk-generated
	$(BLOOD) build blooddisk.main -o $@

dev: setup
	$(BLOOD) build blooddisk.main --dev -o blooddisk-dev

run: blooddisk
	./blooddisk $(if $(DIR),"$(DIR)")

test: setup
	$(BLOOD) test app

check: setup
	$(BLOOD) check app
	$(BLOOD) lint app

desktop: blooddisk
	./tools/desktop "$(ICON)"

remove-desktop:
	./tools/desktop remove

package: blooddisk
	BLOOD="$(BLOOD)" ./tools/package-linux

check-package: package
	./tools/check-package
