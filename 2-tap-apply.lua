local logger = require("logger")
local UIManager = require("ui/uimanager")
local time = require("ui/time")

local PATCH_MARKER = "_tapapply_outside_apply_patched"
local PICKER_MARKER = "_tapapply_change_tracking_patched"
local NO_REBUILD_MARKER = "_tapapply_no_rebuild_patched"

local ADJUSTMENT_GUARD = time.ms(400)

local function isRecentAdjustment(self)
    local last_time = self._tapapply_last_adjustment_time
    return last_time ~= nil and time.since(last_time) <= ADJUSTMENT_GUARD
end

-- Track actual value changes made through NumberPickerWidget arrows/keys.
local function patchNumberPicker()
    local ok, NumberPickerWidget = pcall(require, "ui/widget/numberpickerwidget")
    if not ok then
        logger.warn("TapApply: unable to load NumberPickerWidget:", NumberPickerWidget)
        return false
    end

    if NumberPickerWidget[PICKER_MARKER] then
        return true
    end

    local original_change_value = NumberPickerWidget.changeValue
    if type(original_change_value) ~= "function" then
        logger.warn("TapApply: unsupported NumberPickerWidget implementation")
        return false
    end

    NumberPickerWidget.changeValue = function(self, step)
        local previous_value = self.value
        local previous_index = self.value_index
        local new_value = original_change_value(self, step)

        if self.show_parent
                and (new_value ~= previous_value or self.value_index ~= previous_index) then
            self.show_parent._tapapply_last_adjustment_time = time.now()
        end

        return new_value
    end

    NumberPickerWidget[PICKER_MARKER] = true
    return true
end

local function applySpinValue(self)
    if not self.value_widget or type(self.value_widget.getValue) ~= "function" then
        return
    end

    local value, value_index = self.value_widget:getValue()
    if self.original_value == value then
        return
    end

    self.value = value
    self.value_index = value_index
    self.original_value = value

    if self.callback then
        self.callback(self)
    end
end

local function applyDoubleSpinValues(self)
    if not self.left_widget or not self.right_widget then
        return
    end

    local left_value = self.left_widget:getValue()
    local right_value = self.right_widget:getValue()
    if self.left_value == left_value and self.right_value == right_value then
        return
    end

    self.left_value = left_value
    self.right_value = right_value

    if self.callback then
        self.callback(self.left_value, self.right_value)
    end
end

local function applyDateTimeValues(self)
    if type(self.callback) ~= "function" then
        return
    end

    local year = self.year_widget and self.year_widget:getValue() or nil
    local month = self.month_widget and self.month_widget:getValue() or nil
    local day = self.day_widget and self.day_widget:getValue() or nil
    local hour = self.hour_widget and self.hour_widget:getValue() or nil
    local min = self.min_widget and self.min_widget:getValue() or nil
    local sec = self.sec_widget and self.sec_widget:getValue() or nil

    local changed =
        (self.year ~= nil and self.year ~= year) or
        (self.month ~= nil and self.month ~= month) or
        (self.day ~= nil and self.day ~= day) or
        (self.hour ~= nil and self.hour ~= hour) or
        (self.min ~= nil and self.min ~= min) or
        (self.sec ~= nil and self.sec ~= sec)

    if not changed then
        return
    end

    self.year = year
    self.month = month
    self.day = day
    self.hour = hour
    self.min = min
    self.sec = sec

    self:callback(self)
end

local picker_fields = {
    "value_widget",
    "left_widget",
    "right_widget",
    "year_widget",
    "month_widget",
    "day_widget",
    "hour_widget",
    "min_widget",
    "sec_widget",
}

local function tapHitsPicker(self, pos)
    for _, field in ipairs(picker_fields) do
        local widget = self[field]
        local dimen = widget and widget.dimen
        if dimen and not pos:notIntersectWith(dimen) then
            return true
        end
    end
    return false
end

-- Defer the outside-tap decision until the current input event has finished.
local function makeOutsideTapWrapper(original_method, frame_field, apply_pending)
    return function(self, arg, ges_ev)
        local tap_pos = ges_ev and ges_ev.pos
        if not tap_pos then
            return original_method(self, arg, ges_ev)
        end

        if self._tapapply_close_pending then
            return true
        end
        self._tapapply_close_pending = true

        UIManager:nextTick(function()
            self._tapapply_close_pending = nil

            local frame = self[frame_field]
            if not frame or not frame.dimen then
                return original_method(self, arg, ges_ev)
            end

            -- A tap inside the current dialog is not a close request.
            if not tap_pos:notIntersectWith(frame.dimen) then
                return
            end

            -- Guard against a stale dialog frame after a picker interaction.
            if tapHitsPicker(self, tap_pos) then
                return
            end

            apply_pending(self)
            return original_method(self, arg, ges_ev)
        end)

        return true
    end
end

local function patchWidget(module_name, frame_field, apply_pending)
    local ok, widget_class = pcall(require, module_name)
    if not ok then
        logger.warn("TapApply: unable to load", module_name, widget_class)
        return false
    end

    if type(widget_class) ~= "table" or type(widget_class.onTapClose) ~= "function" then
        logger.warn("TapApply: unsupported widget:", module_name)
        return false
    end

    if widget_class[PATCH_MARKER] then
        return true
    end

    local original_init = widget_class.init
    if type(original_init) == "function" then
        widget_class.init = function(self, ...)
            if not self._tapapply_cancel_callback_wrapped then
                local original_cancel_callback = self.cancel_callback
                self.cancel_callback = function(...)
                    self._tapapply_explicit_cancel = true
                    if type(original_cancel_callback) == "function" then
                        return original_cancel_callback(...)
                    end
                end
                self._tapapply_cancel_callback_wrapped = true
            end

            return original_init(self, ...)
        end
    end

    local original_on_close = widget_class.onClose
    if type(original_on_close) == "function" then
        widget_class.onClose = function(self, ...)
            if not self._tapapply_explicit_cancel and isRecentAdjustment(self) then
                apply_pending(self)
            end
            return original_on_close(self, ...)
        end
    end

    local original_on_tap_close = widget_class.onTapClose
    widget_class.onTapClose = makeOutsideTapWrapper(
        original_on_tap_close,
        frame_field,
        apply_pending
    )

    widget_class[PATCH_MARKER] = true
    return true
end

-- Locate the final Apply button in the stock v2026.07.2 widget hierarchy.
local function getApplyButton(self, is_double)
    local vertical_group
    if is_double then
        vertical_group = self.widget_frame and self.widget_frame[1]
    else
        vertical_group = self.vgroup
    end

    local buttons_container = vertical_group and vertical_group[3]
    local button_table = buttons_container and buttons_container[1]
    local rows = button_table and button_table.buttons_layout
    local last_row = rows and rows[#rows]
    return last_row and last_row[#last_row]
end

local function refreshApplyButton(self, is_double)
    local button = self._tapapply_apply_button
    if not button then
        return
    end

    local changed
    if is_double then
        changed = self.left_value ~= self.left_widget:getValue()
            or self.right_value ~= self.right_widget:getValue()
    else
        changed = self.original_value ~= self.value_widget:getValue()
    end

    local enabled = self.ok_always_enabled or changed
    if button.enabled == enabled then
        return
    end

    button:enableDisable(enabled)

    -- Button:enableDisable changes the appearance/state; repaint the dialog
    -- only when the enabled state actually changes.
    local frame = is_double and self.widget_frame or self.spin_frame
    if frame and frame.dimen then
        UIManager:setDirty(self, function()
            return "ui", frame.dimen
        end)
    end
end

-- Keep the NumberPickerWidget instances alive while changing their values.
-- Stock SpinWidget/DoubleSpinWidget rebuild their entire dialog in this callback.
local function patchPickerRefresh(module_name, is_double)
    local ok, widget_class = pcall(require, module_name)
    if not ok then
        logger.warn("TapApply: unable to load", module_name, widget_class)
        return false
    end

    if type(widget_class) ~= "table" or type(widget_class.update) ~= "function" then
        logger.warn("TapApply: unsupported update method:", module_name)
        return false
    end

    if widget_class[NO_REBUILD_MARKER] then
        return true
    end

    local original_update = widget_class.update
    widget_class.update = function(self, ...)
        local result = original_update(self, ...)

        self._tapapply_apply_button = getApplyButton(self, is_double)

        if is_double then
            if self.left_widget then
                self.left_widget.picker_updated_callback = function()
                    refreshApplyButton(self, true)
                end
            end
            if self.right_widget then
                self.right_widget.picker_updated_callback = function()
                    refreshApplyButton(self, true)
                end
            end
        elseif self.value_widget then
            self.value_widget.picker_updated_callback = function()
                refreshApplyButton(self, false)
            end
        end

        refreshApplyButton(self, is_double)
        return result
    end

    widget_class[NO_REBUILD_MARKER] = true
    return true
end

patchNumberPicker()

patchWidget("ui/widget/spinwidget", "spin_frame", applySpinValue)
patchWidget("ui/widget/doublespinwidget", "widget_frame", applyDoubleSpinValues)
patchWidget("ui/widget/datetimewidget", "date_frame", applyDateTimeValues)

patchPickerRefresh("ui/widget/spinwidget", false)
patchPickerRefresh("ui/widget/doublespinwidget", true)
