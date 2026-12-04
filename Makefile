PROJECT_NAME = wifi_census
FAP_APPID = flipper_wifi_census

# Local override: create a gitignored `local.mk` with your real path, e.g.
#   FLIPPER_FIRMWARE_PATH = /home/you/flipperzero-firmware
# The committed default below is a placeholder on purpose — never commit a real path.
-include local.mk
FLIPPER_FIRMWARE_PATH ?= <Path>/flipperzero-firmware
PWD = $(shell pwd)

ifeq ($(origin CC),default)
CC = gcc
endif
CFLAGS = -Wall -Wextra -Werror -std=c11 -I.
BUILD = build

.PHONY: all help test test-bins prepare fap clean clean_firmware format format-check linter tool

all: test

help:
	@echo "Targets for $(PROJECT_NAME):"
	@echo "  make test           - Build and run host unit tests (domain + application)"
	@echo "  make test-bins      - Build the unit tests without running them"
	@echo "  make prepare        - Symlink app into firmware applications_user"
	@echo "  make fap            - Clean firmware build + compile .fap"
	@echo "  make format         - clang-format"
	@echo "  make format-check   - clang-format dry run (CI)"
	@echo "  make linter         - cppcheck"
	@echo "  make clean          - Remove build/"
	@echo "  make clean_firmware - rm firmware build dir"

# --- host tests ---
# Each tests/test_*.c is its own suite with its own `main`, linked into test_wc_<suite>.
# Suites whose main is not tests/test_<suite>.c get an explicit rule.
SRCS = src/domain/wc_version_info.c src/domain/wc_observation.c src/domain/wc_signature.c src/domain/wc_census.c src/domain/wc_capture_codec.c src/domain/wc_compare.c src/domain/wc_known.c src/domain/wc_marauder_parse.c src/domain/wc_line_assembler.c src/domain/wc_timefmt.c src/domain/wc_probe_frame.c src/domain/wc_pcap_reader.c src/application/wc_scan_service.c src/application/wc_capture_service.c src/application/wc_compare_service.c src/application/wc_known_service.c src/application/wc_settings_service.c src/application/wc_merge_service.c src/application/wc_import_service.c
TEST_BINS = $(BUILD)/test_wc_smoke $(BUILD)/test_wc_signature $(BUILD)/test_wc_census $(BUILD)/test_wc_codec $(BUILD)/test_wc_compare $(BUILD)/test_wc_known $(BUILD)/test_wc_parse $(BUILD)/test_wc_lineasm $(BUILD)/test_wc_app $(BUILD)/test_wc_timefmt $(BUILD)/test_wc_probe $(BUILD)/test_wc_pcap

$(BUILD)/test_wc_smoke: $(BUILD)/src/domain/wc_version_info.o
$(BUILD)/test_wc_signature: $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o
$(BUILD)/test_wc_census: $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o $(BUILD)/src/domain/wc_census.o
$(BUILD)/test_wc_codec: $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o $(BUILD)/src/domain/wc_census.o $(BUILD)/src/domain/wc_capture_codec.o
$(BUILD)/test_wc_compare: $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o $(BUILD)/src/domain/wc_census.o $(BUILD)/src/domain/wc_compare.o
$(BUILD)/test_wc_known: $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o $(BUILD)/src/domain/wc_known.o
$(BUILD)/test_wc_parse: $(BUILD)/tests/test_marauder_parse.o $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_marauder_parse.o
	$(CC) $(CFLAGS) -o $@ $^
$(BUILD)/test_wc_lineasm: $(BUILD)/tests/test_line_assembler.o $(BUILD)/src/domain/wc_line_assembler.o
	$(CC) $(CFLAGS) -o $@ $^
$(BUILD)/test_wc_app: $(BUILD)/tests/test_app_services.o $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_signature.o $(BUILD)/src/domain/wc_census.o $(BUILD)/src/domain/wc_capture_codec.o $(BUILD)/src/domain/wc_compare.o $(BUILD)/src/domain/wc_known.o $(BUILD)/src/domain/wc_marauder_parse.o $(BUILD)/src/application/wc_scan_service.o $(BUILD)/src/application/wc_capture_service.o $(BUILD)/src/application/wc_compare_service.o $(BUILD)/src/application/wc_known_service.o $(BUILD)/src/application/wc_settings_service.o $(BUILD)/src/application/wc_merge_service.o $(BUILD)/src/application/wc_import_service.o $(BUILD)/src/domain/wc_pcap_reader.o $(BUILD)/src/domain/wc_probe_frame.o
	$(CC) $(CFLAGS) -o $@ $^
$(BUILD)/test_wc_timefmt: $(BUILD)/src/domain/wc_timefmt.o
$(BUILD)/test_wc_probe: $(BUILD)/tests/test_probe_frame.o $(BUILD)/src/domain/wc_observation.o $(BUILD)/src/domain/wc_probe_frame.o
	$(CC) $(CFLAGS) -o $@ $^
$(BUILD)/test_wc_pcap: $(BUILD)/tests/test_pcap_reader.o $(BUILD)/src/domain/wc_pcap_reader.o
	$(CC) $(CFLAGS) -o $@ $^

test: test-bins
	@for t in $(TEST_BINS); do ./$$t || exit 1; done
test-bins: $(TEST_BINS)

$(BUILD)/test_wc_%: $(BUILD)/tests/test_%.o
	$(CC) $(CFLAGS) -o $@ $^
$(BUILD)/%.o: %.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) -MMD -MP -c $< -o $@
.SECONDARY:
-include $(shell find $(BUILD) -name '*.d' 2>/dev/null)

# --- format / lint ---
FORMAT_FILES := $(shell git ls-files '*.c' '*.h' 2>/dev/null)
LINT_FILES := $(shell git ls-files '*.c' 2>/dev/null)
format:
	clang-format -i $(FORMAT_FILES)
format-check:
	clang-format --dry-run --Werror $(FORMAT_FILES)

# unusedFunction suppression: main.c's entry point (wc_app) is only called by the firmware
# loader, invisible to cppcheck from this host source set.
# tools/cppcheck_shims.h expands with_view_model() for the analyser: without it cppcheck hits
# an AST error and skips the whole file, reporting nothing while looking green.
linter:
	cppcheck --enable=all --inline-suppr --error-exitcode=1 -I. \
		--include=tools/cppcheck_shims.h \
		--suppress=missingIncludeSystem \
		--suppress=unmatchedSuppression \
		--suppress=unusedFunction:main.c \
		--suppress=checkersReport \
		--suppress=normalCheckLevelMaxBranches \
		--suppress=nullPointerOutOfMemory \
		$(LINT_FILES)

# --- build the .fap via the firmware tree (ufbt/fbt; not available in this sandbox) ---
prepare:
	@if [ -d "$(FLIPPER_FIRMWARE_PATH)" ]; then \
		mkdir -p $(FLIPPER_FIRMWARE_PATH)/applications_user; \
		ln -sfn $(PWD) $(FLIPPER_FIRMWARE_PATH)/applications_user/$(PROJECT_NAME); \
		echo "Linked to $(FLIPPER_FIRMWARE_PATH)/applications_user/$(PROJECT_NAME)"; \
	else \
		echo "Firmware not found at $(FLIPPER_FIRMWARE_PATH)"; \
	fi

clean_firmware:
	@if [ -d "$(FLIPPER_FIRMWARE_PATH)/build" ]; then \
		rm -rf $(FLIPPER_FIRMWARE_PATH)/build; \
	fi

fap: prepare clean_firmware clean
	@if [ -d "$(FLIPPER_FIRMWARE_PATH)" ]; then \
		cd $(FLIPPER_FIRMWARE_PATH) && ./fbt fap_$(FAP_APPID); \
	fi

TOOL_DOMAIN = src/domain/wc_compare.c src/domain/wc_pcap_reader.c src/domain/wc_probe_frame.c src/domain/wc_observation.c src/domain/wc_signature.c src/domain/wc_census.c src/domain/wc_capture_codec.c

tool:
	$(CC) $(CFLAGS) -o wc_import tools/wc_import.c $(TOOL_DOMAIN)
	$(CC) $(CFLAGS) -o wc_merge tools/wc_merge.c $(TOOL_DOMAIN)
	$(CC) $(CFLAGS) -o wc_iefp tools/wc_iefp.c $(TOOL_DOMAIN)
	$(CC) $(CFLAGS) -o wc_compare tools/wc_compare.c $(TOOL_DOMAIN)
	$(CC) $(CFLAGS) -o wc_clean tools/wc_clean.c $(TOOL_DOMAIN)

clean:
	rm -rf $(BUILD) wc_import wc_merge wc_iefp wc_compare wc_clean
