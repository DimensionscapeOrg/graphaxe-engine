package gxe.physics.two.backends.box2dnative._internal;

#if (cpp && gxe_box2d_native)
@:build(gxe.physics.two.backends.box2dnative._internal.NativeBox2DBuildMacro.build())
@:dox(hide)
extern class NativeBox2DBridge
{
	@:native("physics2d_native_world_create") public static function worldCreate(gravityX:Float, gravityY:Float, allowSleep:Bool, continuousCollision:Bool, subSteps:Int):Int;
	@:native("physics2d_native_world_destroy") public static function worldDestroy(worldHandle:Int):Void;
	@:native("physics2d_native_world_step") public static function worldStep(worldHandle:Int, delta:Float):Void;
	@:native("physics2d_native_world_set_gravity") public static function worldSetGravity(worldHandle:Int, gravityX:Float, gravityY:Float):Void;

	@:native("physics2d_native_body_create") public static function bodyCreate(worldHandle:Int, type:Int, x:Float, y:Float, angle:Float, velocityX:Float, velocityY:Float, angularVelocity:Float, gravityScale:Float, linearDamping:Float, angularDamping:Float, bullet:Bool, fixedRotation:Bool, sleepingAllowed:Bool, awake:Bool, enabled:Bool):Int;
	@:native("physics2d_native_body_destroy") public static function bodyDestroy(worldHandle:Int, bodyHandle:Int):Void;
	@:native("physics2d_native_body_get_type") public static function bodyGetType(worldHandle:Int, bodyHandle:Int):Int;
	@:native("physics2d_native_body_set_type") public static function bodySetType(worldHandle:Int, bodyHandle:Int, type:Int):Void;
	@:native("physics2d_native_body_get_x") public static function bodyGetX(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_get_y") public static function bodyGetY(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_get_angle") public static function bodyGetAngle(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_transform") public static function bodySetTransform(worldHandle:Int, bodyHandle:Int, x:Float, y:Float, angle:Float):Void;
	@:native("physics2d_native_body_get_velocity_x") public static function bodyGetVelocityX(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_get_velocity_y") public static function bodyGetVelocityY(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_linear_velocity") public static function bodySetLinearVelocity(worldHandle:Int, bodyHandle:Int, x:Float, y:Float):Void;
	@:native("physics2d_native_body_get_angular_velocity") public static function bodyGetAngularVelocity(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_angular_velocity") public static function bodySetAngularVelocity(worldHandle:Int, bodyHandle:Int, angularVelocity:Float):Void;
	@:native("physics2d_native_body_get_gravity_scale") public static function bodyGetGravityScale(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_gravity_scale") public static function bodySetGravityScale(worldHandle:Int, bodyHandle:Int, gravityScale:Float):Void;
	@:native("physics2d_native_body_get_linear_damping") public static function bodyGetLinearDamping(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_linear_damping") public static function bodySetLinearDamping(worldHandle:Int, bodyHandle:Int, linearDamping:Float):Void;
	@:native("physics2d_native_body_get_angular_damping") public static function bodyGetAngularDamping(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_set_angular_damping") public static function bodySetAngularDamping(worldHandle:Int, bodyHandle:Int, angularDamping:Float):Void;
	@:native("physics2d_native_body_is_bullet") public static function bodyIsBullet(worldHandle:Int, bodyHandle:Int):Bool;
	@:native("physics2d_native_body_set_bullet") public static function bodySetBullet(worldHandle:Int, bodyHandle:Int, bullet:Bool):Void;
	@:native("physics2d_native_body_is_fixed_rotation") public static function bodyIsFixedRotation(worldHandle:Int, bodyHandle:Int):Bool;
	@:native("physics2d_native_body_set_fixed_rotation") public static function bodySetFixedRotation(worldHandle:Int, bodyHandle:Int, fixedRotation:Bool):Void;
	@:native("physics2d_native_body_is_sleep_enabled") public static function bodyIsSleepEnabled(worldHandle:Int, bodyHandle:Int):Bool;
	@:native("physics2d_native_body_set_sleep_enabled") public static function bodySetSleepEnabled(worldHandle:Int, bodyHandle:Int, sleepingAllowed:Bool):Void;
	@:native("physics2d_native_body_is_awake") public static function bodyIsAwake(worldHandle:Int, bodyHandle:Int):Bool;
	@:native("physics2d_native_body_set_awake") public static function bodySetAwake(worldHandle:Int, bodyHandle:Int, awake:Bool):Void;
	@:native("physics2d_native_body_is_enabled") public static function bodyIsEnabled(worldHandle:Int, bodyHandle:Int):Bool;
	@:native("physics2d_native_body_set_enabled") public static function bodySetEnabled(worldHandle:Int, bodyHandle:Int, enabled:Bool):Void;
	@:native("physics2d_native_body_get_mass") public static function bodyGetMass(worldHandle:Int, bodyHandle:Int):Float;
	@:native("physics2d_native_body_apply_force") public static function bodyApplyForce(worldHandle:Int, bodyHandle:Int, forceX:Float, forceY:Float, pointX:Float, pointY:Float, wake:Bool):Void;
	@:native("physics2d_native_body_apply_force_to_center") public static function bodyApplyForceToCenter(worldHandle:Int, bodyHandle:Int, forceX:Float, forceY:Float, wake:Bool):Void;
	@:native("physics2d_native_body_apply_impulse") public static function bodyApplyImpulse(worldHandle:Int, bodyHandle:Int, impulseX:Float, impulseY:Float, pointX:Float, pointY:Float, wake:Bool):Void;
	@:native("physics2d_native_body_apply_impulse_to_center") public static function bodyApplyImpulseToCenter(worldHandle:Int, bodyHandle:Int, impulseX:Float, impulseY:Float, wake:Bool):Void;
	@:native("physics2d_native_body_apply_torque") public static function bodyApplyTorque(worldHandle:Int, bodyHandle:Int, torque:Float, wake:Bool):Void;

	@:native("physics2d_native_shape_create_circle") public static function shapeCreateCircle(worldHandle:Int, bodyHandle:Int, radius:Float, offsetX:Float, offsetY:Float, density:Float, friction:Float, restitution:Float, sensor:Bool, categoryBits:Int, maskBits:Int, groupIndex:Int):Int;
	@:native("physics2d_native_shape_create_box") public static function shapeCreateBox(worldHandle:Int, bodyHandle:Int, width:Float, height:Float, offsetX:Float, offsetY:Float, rotation:Float, density:Float, friction:Float, restitution:Float, sensor:Bool, categoryBits:Int, maskBits:Int, groupIndex:Int):Int;
	@:native("physics2d_native_shape_destroy") public static function shapeDestroy(worldHandle:Int, shapeHandle:Int):Void;
	@:native("physics2d_native_shape_set_sensor") public static function shapeSetSensor(worldHandle:Int, shapeHandle:Int, sensor:Bool):Void;
	@:native("physics2d_native_shape_set_filter") public static function shapeSetFilter(worldHandle:Int, shapeHandle:Int, categoryBits:Int, maskBits:Int, groupIndex:Int):Void;
	@:native("physics2d_native_shape_set_material") public static function shapeSetMaterial(worldHandle:Int, shapeHandle:Int, density:Float, friction:Float, restitution:Float):Void;

	@:native("physics2d_native_world_pick_shape_at") public static function worldPickShapeAt(worldHandle:Int, x:Float, y:Float):Int;
	@:native("physics2d_native_world_query_aabb") public static function worldQueryAABB(worldHandle:Int, x:Float, y:Float, width:Float, height:Float):Int;
	@:native("physics2d_native_world_get_query_shape_handle") public static function worldGetQueryShapeHandle(worldHandle:Int, index:Int):Int;
	@:native("physics2d_native_world_raycast_closest") public static function worldRaycastClosest(worldHandle:Int, x1:Float, y1:Float, x2:Float, y2:Float):Bool;
	@:native("physics2d_native_world_get_raycast_shape_handle") public static function worldGetRaycastShapeHandle(worldHandle:Int):Int;
	@:native("physics2d_native_world_get_raycast_point_x") public static function worldGetRaycastPointX(worldHandle:Int):Float;
	@:native("physics2d_native_world_get_raycast_point_y") public static function worldGetRaycastPointY(worldHandle:Int):Float;
	@:native("physics2d_native_world_get_raycast_normal_x") public static function worldGetRaycastNormalX(worldHandle:Int):Float;
	@:native("physics2d_native_world_get_raycast_normal_y") public static function worldGetRaycastNormalY(worldHandle:Int):Float;
	@:native("physics2d_native_world_get_raycast_fraction") public static function worldGetRaycastFraction(worldHandle:Int):Float;
	@:native("physics2d_native_world_get_raycast_distance") public static function worldGetRaycastDistance(worldHandle:Int):Float;

	@:native("physics2d_native_world_get_begin_contact_count") public static function worldGetBeginContactCount(worldHandle:Int):Int;
	@:native("physics2d_native_world_get_begin_contact_shape_a") public static function worldGetBeginContactShapeA(worldHandle:Int, index:Int):Int;
	@:native("physics2d_native_world_get_begin_contact_shape_b") public static function worldGetBeginContactShapeB(worldHandle:Int, index:Int):Int;
	@:native("physics2d_native_world_get_begin_contact_point_x") public static function worldGetBeginContactPointX(worldHandle:Int, index:Int):Float;
	@:native("physics2d_native_world_get_begin_contact_point_y") public static function worldGetBeginContactPointY(worldHandle:Int, index:Int):Float;
	@:native("physics2d_native_world_get_begin_contact_normal_x") public static function worldGetBeginContactNormalX(worldHandle:Int, index:Int):Float;
	@:native("physics2d_native_world_get_begin_contact_normal_y") public static function worldGetBeginContactNormalY(worldHandle:Int, index:Int):Float;
	@:native("physics2d_native_world_get_begin_contact_point_count") public static function worldGetBeginContactPointCount(worldHandle:Int, index:Int):Int;
	@:native("physics2d_native_world_get_end_contact_count") public static function worldGetEndContactCount(worldHandle:Int):Int;
	@:native("physics2d_native_world_get_end_contact_shape_a") public static function worldGetEndContactShapeA(worldHandle:Int, index:Int):Int;
	@:native("physics2d_native_world_get_end_contact_shape_b") public static function worldGetEndContactShapeB(worldHandle:Int, index:Int):Int;
}
#else
class NativeBox2DBridge {}
#end
