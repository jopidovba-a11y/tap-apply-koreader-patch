local logger = require("logger")

local PATCH_MARKER = "_tapapply_outside_apply_patched"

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

local function makeOutsideTapWrapper(original_method, frame_field, apply_pending)
    return function(self, arg, ges_ev)
        local frame = self[frame_field]
        if ges_ev and ges_ev.pos and frame and frame.dimen
                and ges_ev.pos:notIntersectWith(frame.dimen) then
            -- Apply before the original method closes the dialog.
            apply_pending(self)
        end

        return original_method(self, arg, ges_ev)
    end
end

local function patchWidget(module_name, frame_field, apply_pending)
    local ok, widget_class = pcall(require, module_name)
    if not ok then
        logger.warn("TapApply: unable to load", module_name, widget_class)
        return false
    end

    if type(widget_class) ~= "table" or type(widget_class.onTapClose) ~= "function" then
        logger.warn("TapApply: unsupported widget implementation:", module_name)
        return false
    end

    if widget_class[PATCH_MARKER] then
        return true
    end

    local original_method = widget_class.onTapClose
    widget_class.onTapClose = makeOutsideTapWrapper(original_method, frame_field, apply_pending)
    widget_class[PATCH_MARKER] = true
    logger.info("TapApply: patched", module_name)
    return true
end

local patched = 0

if patchWidget("ui/widget/spinwidget", "spin_frame", applySpinValue) then
    patched = patched + 1
end
if patchWidget("ui/widget/doublespinwidget", "widget_frame", applyDoubleSpinValues) then
    patched = patched + 1
end
if patchWidget("ui/widget/datetimewidget", "date_frame", applyDateTimeValues) then
    patched = patched + 1
end

if patched > 0 then
    logger.info("TapApply: enabled for", patched, "numeric picker widgets")
else
    logger.warn("TapApply: no numeric picker widgets were patched")
end
