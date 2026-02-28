APP_NAME = ColorPicker
BUILD_DIR = build
BUNDLE = $(BUILD_DIR)/$(APP_NAME).app
BINARY = $(BUNDLE)/Contents/MacOS/$(APP_NAME)
SOURCE = ColorPicker/main.swift
PLIST = ColorPicker/Info.plist

.PHONY: build run clean

build:
	@mkdir -p "$(BUNDLE)/Contents/MacOS"
	@mkdir -p "$(BUNDLE)/Contents/Resources"
	xcrun swiftc \
		-sdk "$$(xcrun --show-sdk-path)" \
		-o "$(BINARY)" \
		"$(SOURCE)" \
		-framework AppKit \
		-framework Carbon
	@cp "$(PLIST)" "$(BUNDLE)/Contents/Info.plist"
	@echo "Built $(BUNDLE)"

run: build
	@open "$(BUNDLE)"

clean:
	@rm -rf "$(BUILD_DIR)"
	@echo "Cleaned build directory"
