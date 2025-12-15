package gxe.debug;

import gx.display.RenderViewMode;
import gx.display.Shape;
import gx.display.Sprite;
import gx.display.Stage;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.math.Vector3D;
import gx.system.Clipboard;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.ui.ControlState;
import gx.ui.RoundRectSkin;
import gxe.display3d.DisplayObject3D;
import gxe.display3d.Sprite3D;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import gxe.utils.Camera3DUtil;
import gxe.utils.DisplayObject3DUtil;
import lime.ui.KeyCode;

class Object3DDebugOverlay extends Sprite
{
	private static inline final POPUP_WIDTH:Float = 548.0;
	private static inline final POPUP_HEIGHT:Float = 392.0;
	private static inline final PANEL_INSET:Float = 16.0;
	private static inline final VIEW_WIDTH:Float = 320.0;
	private static inline final VIEW_HEIGHT:Float = 234.0;
	private static inline final BUTTON_WIDTH:Float = 84.0;
	private static inline final BUTTON_HEIGHT:Float = 24.0;
	private static inline final POPUP_MARGIN:Float = 18.0;
	private static inline final DRAG_RIG:Int = 0;
	private static inline final DRAG_OBJECT:Int = 1;
	private static inline final DRAG_CAMERA:Int = 2;
	private static inline final DRAG_POSITION:Int = 3;

	public var binding(default, null):Object3DDebugBinding;
	public var onClosed:Void->Void = null;

	private var hostStage:Stage;
	private var active:Bool = false;
	private var currentState:Object3DDebugState;
	private var dismissLayer:Shape;
	private var panelContainer:Sprite;
	private var panelChrome:RoundRectSkin;
	private var headerRule:Shape;
	private var previewFrame:RoundRectSkin;
	private var titleField:TextField;
	private var hintField:TextField;
	private var infoField:TextField;
	private var statusField:TextField;
	private var previewView:View3D;
	private var previewRoot:Sprite3D;
	private var previewObject:DisplayObject3D;
	private var dragSurface:Shape;
	private var copyButton:Button;
	private var resetButton:Button;
	private var closeButton:Button;
	private var dragging:Bool = false;
	private var dragMode:Int = DRAG_RIG;
	private var lastGlobalX:Float = 0.0;
	private var lastGlobalY:Float = 0.0;

	public function new(binding:Object3DDebugBinding)
	{
		super();
		this.binding = binding;

		dismissLayer = new Shape();
		dismissLayer.addEventListener(MouseEvent.MOUSE_DOWN, onDismissMouseDown);
		addChild(dismissLayer);

		panelContainer = new Sprite();
		addChild(panelContainer);

		panelChrome = new RoundRectSkin(POPUP_WIDTH, POPUP_HEIGHT, 0x05111A, 0.96, 10.0);
		panelChrome.borderThickness = 1.0;
		panelChrome.borderColor = 0x1E88C8;
		panelChrome.borderAlpha = 0.88;
		panelContainer.addChild(panelChrome);

		headerRule = new Shape();
		panelContainer.addChild(headerRule);

		previewFrame = new RoundRectSkin(VIEW_WIDTH, VIEW_HEIGHT, 0x02070D, 0.62, 6.0);
		previewFrame.borderThickness = 1.0;
		previewFrame.borderColor = 0x1A73A8;
		previewFrame.borderAlpha = 0.78;
		previewFrame.x = PANEL_INSET;
		previewFrame.y = 74.0;
		panelContainer.addChild(previewFrame);

		titleField = createTextField(260.0, 20.0, binding != null ? binding.title : "3D DEBUGGER", 15, 0xEEF7FF, true, "left", "top");
		titleField.x = PANEL_INSET;
		titleField.y = 12.0;
		panelContainer.addChild(titleField);

		hintField = createTextField(
			POPUP_WIDTH - PANEL_INSET * 2.0,
			32.0,
			"drag: rig   shift+drag: object rot   ctrl+drag: camera   alt+drag: object pos   wheel: zoom   shift+wheel: scale   ctrl+wheel: fov",
			10,
			0x7B95A6,
			false,
			"left",
			"top"
		);
		hintField.x = PANEL_INSET;
		hintField.y = 34.0;
		hintField.wordWrap = true;
		panelContainer.addChild(hintField);

		previewView = createPreviewView();
		previewView.x = PANEL_INSET;
		previewView.y = 74.0;
		panelContainer.addChild(previewView);

		previewRoot = new Sprite3D();
		previewView.add3DChild(previewRoot);

		dragSurface = createHitArea(VIEW_WIDTH, VIEW_HEIGHT);
		dragSurface.x = previewView.x;
		dragSurface.y = previewView.y;
		dragSurface.addEventListener(MouseEvent.MOUSE_DOWN, onDragStarted);
		dragSurface.addEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
		panelContainer.addChild(dragSurface);

		infoField = createTextField(172.0, 208.0, "", 11, 0xDDEAF3, false, "left", "top");
		infoField.x = previewView.x + VIEW_WIDTH + 16.0;
		infoField.y = previewView.y;
		infoField.wordWrap = true;
		panelContainer.addChild(infoField);

		statusField = createTextField(172.0, 56.0, "drag the object into place, then copy the values", 10, 0x7B95A6, false, "left", "top");
		statusField.x = infoField.x;
		statusField.y = infoField.y + 206.0;
		statusField.wordWrap = true;
		panelContainer.addChild(statusField);

		copyButton = createButton("COPY");
		copyButton.x = PANEL_INSET;
		copyButton.y = POPUP_HEIGHT - PANEL_INSET - BUTTON_HEIGHT;
		copyButton.addEventListener(Event.TRIGGERED, onCopyTriggered);
		panelContainer.addChild(copyButton);

		resetButton = createButton("RESET");
		resetButton.x = copyButton.x + BUTTON_WIDTH + 10.0;
		resetButton.y = copyButton.y;
		resetButton.addEventListener(Event.TRIGGERED, onResetTriggered);
		panelContainer.addChild(resetButton);

		closeButton = createButton("CLOSE");
		closeButton.x = POPUP_WIDTH - PANEL_INSET - BUTTON_WIDTH;
		closeButton.y = copyButton.y;
		closeButton.addEventListener(Event.TRIGGERED, onCloseTriggered);
		panelContainer.addChild(closeButton);

		drawChrome();
	}

	override public function dispose():Void
	{
		close();
		dismissLayer.removeEventListener(MouseEvent.MOUSE_DOWN, onDismissMouseDown);
		dragSurface.removeEventListener(MouseEvent.MOUSE_DOWN, onDragStarted);
		dragSurface.removeEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
		copyButton.removeEventListener(Event.TRIGGERED, onCopyTriggered);
		resetButton.removeEventListener(Event.TRIGGERED, onResetTriggered);
		closeButton.removeEventListener(Event.TRIGGERED, onCloseTriggered);
		disposePreviewObject();
		if (previewView != null)
		{
			previewView.dispose();
			previewView = null;
		}
		binding = null;
		currentState = null;
		onClosed = null;
		super.dispose();
	}

	public function isOpen():Bool
	{
		return hostStage != null && parent == hostStage;
	}

	public function show(stage:Stage, anchorGlobalX:Float, anchorGlobalY:Float):Void
	{
		if (stage == null || binding == null) return;
		if (parent != null) removeFromParent();
		hostStage = stage;
		if (binding.onOpened != null) binding.onOpened();
		stage.addChild(this);
		active = true;
		refreshFromBinding();
		updateDismissBounds();
		positionPanel(anchorGlobalX, anchorGlobalY);
		stage.addEventListener(MouseEvent.MOUSE_MOVE, onStageMouseMove);
		stage.addEventListener(MouseEvent.MOUSE_UP, onStageMouseUp);
		stage.addEventListener(MouseEvent.RIGHT_MOUSE_UP, onStageMouseUp);
		stage.addEventListener(KeyboardEvent.KEY_DOWN, onStageKeyDown);
	}

	public function close():Void
	{
		if (!active && hostStage == null && parent == null) return;
		if (hostStage != null)
		{
			hostStage.removeEventListener(MouseEvent.MOUSE_MOVE, onStageMouseMove);
			hostStage.removeEventListener(MouseEvent.MOUSE_UP, onStageMouseUp);
			hostStage.removeEventListener(MouseEvent.RIGHT_MOUSE_UP, onStageMouseUp);
			hostStage.removeEventListener(KeyboardEvent.KEY_DOWN, onStageKeyDown);
		}
		dragging = false;
		if (parent != null) removeFromParent();
		var shouldNotify = active;
		active = false;
		hostStage = null;
		if (shouldNotify && binding != null && binding.onClosed != null)
		{
			binding.onClosed();
		}
		if (shouldNotify && onClosed != null)
		{
			onClosed();
		}
	}

	private function refreshFromBinding():Void
	{
		if (binding == null) return;
		titleField.text = binding.title != null ? binding.title : "3D DEBUGGER";
		currentState = binding.readState != null ? binding.readState() : new Object3DDebugState();
		if (currentState == null) currentState = new Object3DDebugState();
		installPreviewObject();
		applyState(false);
		setStatus("drag the object into place, then copy the values");
	}

	private function installPreviewObject():Void
	{
		disposePreviewObject();
		if (binding == null || binding.createObject == null) return;
		previewObject = binding.createObject();
		if (previewObject != null)
		{
			previewRoot.addChild(previewObject);
		}
	}

	private function disposePreviewObject():Void
	{
		if (previewObject != null)
		{
			previewObject.removeFromParent();
			previewObject.dispose();
			previewObject = null;
		}
	}

	private function applyState(pushToTarget:Bool):Void
	{
		if (currentState == null) return;
		applyCamera(currentState);
		applyObjectState(currentState);
		updateInfo();
		previewView.invalidateScene();
		if (pushToTarget && binding != null && binding.applyState != null)
		{
			binding.applyState(currentState.clone());
		}
	}

	private function applyCamera(state:Object3DDebugState):Void
	{
		previewView.camera.fieldOfView = state.fieldOfView;
		previewView.camera.setPosition(state.cameraX, state.cameraY, state.cameraZ);
		Camera3DUtil.lookAtPoint(previewView.camera, new Vector3D(state.cameraX, state.cameraY, state.cameraZ), new Vector3D(0.0, 0.0, 0.0));
	}

	private function applyObjectState(state:Object3DDebugState):Void
	{
		previewRoot.rotationX = state.rigRotationX;
		previewRoot.rotationY = state.rigRotationY;
		previewRoot.rotationZ = state.rigRotationZ;
		if (previewObject != null)
		{
			previewObject.x = state.objectX;
			previewObject.y = state.objectY;
			previewObject.z = state.objectZ;
			previewObject.rotationX = state.objectRotationX;
			previewObject.rotationY = state.objectRotationY;
			previewObject.rotationZ = state.objectRotationZ;
			previewObject.scaleX = state.objectScaleX;
			previewObject.scaleY = state.objectScaleY;
			previewObject.scaleZ = state.objectScaleZ;
		}
	}

	private function updateInfo():Void
	{
		if (currentState == null) return;
		infoField.text = [
			"camera",
			"  x " + formatFloat(currentState.cameraX),
			"  y " + formatFloat(currentState.cameraY),
			"  z " + formatFloat(currentState.cameraZ),
			"  fov " + formatFloat(currentState.fieldOfView),
			"",
			"rig rot",
			"  x " + formatFloat(currentState.rigRotationX),
			"  y " + formatFloat(currentState.rigRotationY),
			"  z " + formatFloat(currentState.rigRotationZ),
			"",
			"object pos",
			"  x " + formatFloat(currentState.objectX),
			"  y " + formatFloat(currentState.objectY),
			"  z " + formatFloat(currentState.objectZ),
			"",
			"object rot",
			"  x " + formatFloat(currentState.objectRotationX),
			"  y " + formatFloat(currentState.objectRotationY),
			"  z " + formatFloat(currentState.objectRotationZ),
			"",
			"object scale",
			"  x " + formatFloat(currentState.objectScaleX),
			"  y " + formatFloat(currentState.objectScaleY),
			"  z " + formatFloat(currentState.objectScaleZ)
		].join("\n");
	}

	private function updateDismissBounds():Void
	{
		if (hostStage == null) return;
		dismissLayer.clear();
		dismissLayer.beginFill(0x000000, 0.28);
		dismissLayer.drawRectangle(0.0, 0.0, hostStage.stageWidth, hostStage.stageHeight);
		dismissLayer.endFill();
	}

	private function positionPanel(anchorGlobalX:Float, anchorGlobalY:Float):Void
	{
		if (hostStage == null) return;
		var maxX = hostStage.stageWidth - POPUP_WIDTH - POPUP_MARGIN;
		var maxY = hostStage.stageHeight - POPUP_HEIGHT - POPUP_MARGIN;
		panelContainer.x = clamp(anchorGlobalX, POPUP_MARGIN, maxX);
		panelContainer.y = clamp(anchorGlobalY, POPUP_MARGIN, maxY);
	}

	private function setStatus(value:String):Void
	{
		if (statusField != null) statusField.text = value;
	}

	private function serializeCurrentState():String
	{
		if (binding != null && binding.serialize != null)
		{
			return binding.serialize(currentState.clone());
		}

		return [
			"cameraX=" + formatFloat(currentState.cameraX),
			"cameraY=" + formatFloat(currentState.cameraY),
			"cameraZ=" + formatFloat(currentState.cameraZ),
			"fieldOfView=" + formatFloat(currentState.fieldOfView),
			"rigRotationX=" + formatFloat(currentState.rigRotationX),
			"rigRotationY=" + formatFloat(currentState.rigRotationY),
			"rigRotationZ=" + formatFloat(currentState.rigRotationZ),
			"objectX=" + formatFloat(currentState.objectX),
			"objectY=" + formatFloat(currentState.objectY),
			"objectZ=" + formatFloat(currentState.objectZ),
			"objectRotationX=" + formatFloat(currentState.objectRotationX),
			"objectRotationY=" + formatFloat(currentState.objectRotationY),
			"objectRotationZ=" + formatFloat(currentState.objectRotationZ),
			"objectScaleX=" + formatFloat(currentState.objectScaleX),
			"objectScaleY=" + formatFloat(currentState.objectScaleY),
			"objectScaleZ=" + formatFloat(currentState.objectScaleZ)
		].join("\n");
	}

	private function onDismissMouseDown(event:MouseEvent):Void
	{
		if (event.currentTarget == dismissLayer)
		{
			event.stopImmediatePropagation();
			close();
		}
	}

	private function onDragStarted(event:MouseEvent):Void
	{
		dragging = true;
		lastGlobalX = event.globalX;
		lastGlobalY = event.globalY;
		dragMode = event.altKey ? DRAG_POSITION : event.ctrlKey ? DRAG_CAMERA : event.shiftKey ? DRAG_OBJECT : DRAG_RIG;
		setStatus(switch (dragMode)
		{
			case DRAG_CAMERA: "camera drag active";
			case DRAG_OBJECT: "object rotation drag active";
			case DRAG_POSITION: "object position drag active";
			default: "rig drag active";
		});
		event.stopImmediatePropagation();
	}

	private function onStageMouseMove(event:MouseEvent):Void
	{
		if (!dragging || currentState == null) return;
		var dx = event.globalX - lastGlobalX;
		var dy = event.globalY - lastGlobalY;
		lastGlobalX = event.globalX;
		lastGlobalY = event.globalY;

		switch (dragMode)
		{
			case DRAG_CAMERA:
				currentState.cameraX += dx * 0.02;
				currentState.cameraY += dy * 0.02;
			case DRAG_OBJECT:
				currentState.objectRotationY += dx * 0.01;
				currentState.objectRotationX += dy * 0.01;
			case DRAG_POSITION:
				currentState.objectX += dx * 0.01;
				currentState.objectY += dy * 0.01;
			default:
				currentState.rigRotationZ += dx * 0.01;
				currentState.rigRotationX = clamp(currentState.rigRotationX + dy * 0.01, -Math.PI, Math.PI);
		}

		applyState(true);
		event.stopImmediatePropagation();
	}

	private function onStageMouseUp(event:MouseEvent):Void
	{
		if (!dragging) return;
		dragging = false;
		setStatus("drag the object into place, then copy the values");
		event.stopImmediatePropagation();
	}

	private function onWheel(event:MouseEvent):Void
	{
		if (currentState == null) return;
		if (event.shiftKey)
		{
			var nextScale = Math.max(0.05, currentState.objectScaleX - event.deltaY * 0.04);
			currentState.objectScaleX = nextScale;
			currentState.objectScaleY = nextScale;
			currentState.objectScaleZ = nextScale;
			setStatus("uniform scale adjusted");
		}
		else if (event.ctrlKey)
		{
			currentState.fieldOfView = clamp(currentState.fieldOfView - event.deltaY * 0.22, 8.0, 55.0);
			setStatus("field of view adjusted");
		}
		else
		{
			currentState.cameraZ = clamp(currentState.cameraZ + event.deltaY * 0.16, -24.0, -1.0);
			setStatus("camera zoom adjusted");
		}
		applyState(true);
		event.stopImmediatePropagation();
	}

	private function onStageKeyDown(event:KeyboardEvent):Void
	{
		switch (event.keyCode)
		{
			case KeyCode.ESCAPE:
				close();
				event.stopImmediatePropagation();
			case KeyCode.C:
				Clipboard.text = serializeCurrentState();
				setStatus("copied values to clipboard");
				event.stopImmediatePropagation();
			case KeyCode.R:
				if (binding != null && binding.readState != null)
				{
					currentState = binding.readState();
					if (currentState == null) currentState = new Object3DDebugState();
					applyState(true);
				}
				setStatus("reset to current live values");
				event.stopImmediatePropagation();
			default:
		}
	}

	private function onCopyTriggered(_:Event):Void
	{
		Clipboard.text = serializeCurrentState();
		setStatus("copied values to clipboard");
	}

	private function onResetTriggered(_:Event):Void
	{
		if (binding != null && binding.readState != null)
		{
			currentState = binding.readState();
			if (currentState == null) currentState = new Object3DDebugState();
			applyState(true);
		}
		setStatus("reset to current live values");
	}

	private function onCloseTriggered(_:Event):Void
	{
		close();
	}

	private function drawChrome():Void
	{
		headerRule.clear();
		headerRule.beginFill(0x1E88C8, 0.72);
		headerRule.drawRectangle(PANEL_INSET, 64.0, POPUP_WIDTH - PANEL_INSET * 2.0, 1.0);
		headerRule.endFill();
	}

	private function createPreviewView():View3D
	{
		var view = new View3D(VIEW_WIDTH, VIEW_HEIGHT);
		view.renderViewMode = RenderViewMode.OFFSCREEN;
		view.hitTestPassthrough = true;
		view.clear = true;
		view.clearColor = 0x000000;
		view.clearAlpha = 0.0;
		view.stage3D.clear = false;
		view.stage3D.clearColor = 0x000000;
		view.stage3D.clearAlpha = 0.0;
		view.stage3D.ambientLightColor = 0xAEC6D6;
		view.stage3D.ambientLightIntensity = 0.18;

		var keyLight = new DirectionalLight(0xE9F3FA, 1.18);
		DisplayObject3DUtil.lookAtPoint(keyLight, new Vector3D(-4.8, -2.9, -6.8), new Vector3D(0.0, 0.0, 0.0));
		view.add3DChild(keyLight);

		var fillLight = new DirectionalLight(0x6AA3CD, 0.46);
		DisplayObject3DUtil.lookAtPoint(fillLight, new Vector3D(3.8, -1.4, -7.6), new Vector3D(0.0, 0.0, 0.0));
		view.add3DChild(fillLight);

		var rimLight = new DirectionalLight(0xC4D9E7, 0.54);
		DisplayObject3DUtil.lookAtPoint(rimLight, new Vector3D(0.6, 2.8, -4.2), new Vector3D(0.0, 0.0, 0.0));
		view.add3DChild(rimLight);

		if (binding != null && binding.configureView != null)
		{
			binding.configureView(view);
		}

		return view;
	}

	private static function createTextField(width:Float, height:Float, text:String, size:Int, color:Int, bold:Bool, horizontalAlign:String, verticalAlign:String):TextField
	{
		var format = new TextFormat("", size, color, horizontalAlign, verticalAlign);
		format.bold = bold;
		var field = new TextField(width, height, text, format);
		field.batchable = true;
		field.wordWrap = false;
		return field;
	}

	private static function createHitArea(width:Float, height:Float):Shape
	{
		var shape = new Shape();
		shape.beginFill(0xFFFFFF, 0.001);
		shape.drawRoundRectangle(0.0, 0.0, width, height, 6.0, 6.0);
		shape.endFill();
		return shape;
	}

	private static function createButton(text:String):Button
	{
		var button = new Button(text);
		var format = new TextFormat("", 10, 0xDDEAF3, "center", "center");
		format.bold = true;
		button.textFormat = format;
		button.scaleWhenDown = 1.0;
		button.scaleWhenOver = 1.0;
		button.width = BUTTON_WIDTH;
		button.height = BUTTON_HEIGHT;
		button.skinFactory = function(state:ControlState) return createButtonSkin(state);
		return button;
	}

	private static function createButtonSkin(state:ControlState)
	{
		var fill = switch (state)
		{
			case ControlState.DOWN, ControlState.SELECTED_DOWN: 0x0A2A3D;
			case ControlState.OVER, ControlState.SELECTED_OVER: 0x072131;
			default: 0x031019;
		};
		var skin = new RoundRectSkin(BUTTON_WIDTH, BUTTON_HEIGHT, fill, 0.9, 4.0);
		skin.borderThickness = 1.0;
		skin.borderColor = 0x1E88C8;
		return skin;
	}

	private static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return Math.max(min, Math.min(max, value));
	}

	private static function formatFloat(value:Float):String
	{
		var rounded = Math.round(value * 1000.0) / 1000.0;
		var raw = Std.string(rounded);
		if (raw.indexOf(".") < 0) raw += ".0";
		return raw;
	}
}
