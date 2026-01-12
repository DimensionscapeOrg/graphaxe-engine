#ifndef GRAPHAXE_ENGINE_NATIVE_BOX2D_H
#define GRAPHAXE_ENGINE_NATIVE_BOX2D_H

#ifdef __cplusplus
extern "C"
{
#endif

int physics2d_native_world_create(float gravityX, float gravityY, bool allowSleep, bool continuousCollision, int subSteps);
void physics2d_native_world_destroy(int worldHandle);
void physics2d_native_world_step(int worldHandle, float delta);
void physics2d_native_world_set_gravity(int worldHandle, float gravityX, float gravityY);

int physics2d_native_body_create(int worldHandle, int type, float x, float y, float angle, float velocityX, float velocityY, float angularVelocity, float gravityScale, float linearDamping, float angularDamping, bool bullet, bool fixedRotation, bool sleepingAllowed, bool awake, bool enabled);
void physics2d_native_body_destroy(int worldHandle, int bodyHandle);
int physics2d_native_body_get_type(int worldHandle, int bodyHandle);
void physics2d_native_body_set_type(int worldHandle, int bodyHandle, int type);
float physics2d_native_body_get_x(int worldHandle, int bodyHandle);
float physics2d_native_body_get_y(int worldHandle, int bodyHandle);
float physics2d_native_body_get_angle(int worldHandle, int bodyHandle);
void physics2d_native_body_set_transform(int worldHandle, int bodyHandle, float x, float y, float angle);
float physics2d_native_body_get_velocity_x(int worldHandle, int bodyHandle);
float physics2d_native_body_get_velocity_y(int worldHandle, int bodyHandle);
void physics2d_native_body_set_linear_velocity(int worldHandle, int bodyHandle, float x, float y);
float physics2d_native_body_get_angular_velocity(int worldHandle, int bodyHandle);
void physics2d_native_body_set_angular_velocity(int worldHandle, int bodyHandle, float angularVelocity);
float physics2d_native_body_get_gravity_scale(int worldHandle, int bodyHandle);
void physics2d_native_body_set_gravity_scale(int worldHandle, int bodyHandle, float gravityScale);
float physics2d_native_body_get_linear_damping(int worldHandle, int bodyHandle);
void physics2d_native_body_set_linear_damping(int worldHandle, int bodyHandle, float linearDamping);
float physics2d_native_body_get_angular_damping(int worldHandle, int bodyHandle);
void physics2d_native_body_set_angular_damping(int worldHandle, int bodyHandle, float angularDamping);
bool physics2d_native_body_is_bullet(int worldHandle, int bodyHandle);
void physics2d_native_body_set_bullet(int worldHandle, int bodyHandle, bool bullet);
bool physics2d_native_body_is_fixed_rotation(int worldHandle, int bodyHandle);
void physics2d_native_body_set_fixed_rotation(int worldHandle, int bodyHandle, bool fixedRotation);
bool physics2d_native_body_is_sleep_enabled(int worldHandle, int bodyHandle);
void physics2d_native_body_set_sleep_enabled(int worldHandle, int bodyHandle, bool sleepingAllowed);
bool physics2d_native_body_is_awake(int worldHandle, int bodyHandle);
void physics2d_native_body_set_awake(int worldHandle, int bodyHandle, bool awake);
bool physics2d_native_body_is_enabled(int worldHandle, int bodyHandle);
void physics2d_native_body_set_enabled(int worldHandle, int bodyHandle, bool enabled);
float physics2d_native_body_get_mass(int worldHandle, int bodyHandle);
void physics2d_native_body_apply_force(int worldHandle, int bodyHandle, float forceX, float forceY, float pointX, float pointY, bool wake);
void physics2d_native_body_apply_force_to_center(int worldHandle, int bodyHandle, float forceX, float forceY, bool wake);
void physics2d_native_body_apply_impulse(int worldHandle, int bodyHandle, float impulseX, float impulseY, float pointX, float pointY, bool wake);
void physics2d_native_body_apply_impulse_to_center(int worldHandle, int bodyHandle, float impulseX, float impulseY, bool wake);
void physics2d_native_body_apply_torque(int worldHandle, int bodyHandle, float torque, bool wake);

int physics2d_native_shape_create_circle(int worldHandle, int bodyHandle, float radius, float offsetX, float offsetY, float density, float friction, float restitution, bool sensor, int categoryBits, int maskBits, int groupIndex);
int physics2d_native_shape_create_box(int worldHandle, int bodyHandle, float width, float height, float offsetX, float offsetY, float rotation, float density, float friction, float restitution, bool sensor, int categoryBits, int maskBits, int groupIndex);
void physics2d_native_shape_destroy(int worldHandle, int shapeHandle);
void physics2d_native_shape_set_sensor(int worldHandle, int shapeHandle, bool sensor);
void physics2d_native_shape_set_filter(int worldHandle, int shapeHandle, int categoryBits, int maskBits, int groupIndex);
void physics2d_native_shape_set_material(int worldHandle, int shapeHandle, float density, float friction, float restitution);

int physics2d_native_world_pick_shape_at(int worldHandle, float x, float y);
int physics2d_native_world_query_aabb(int worldHandle, float x, float y, float width, float height);
int physics2d_native_world_get_query_shape_handle(int worldHandle, int index);
bool physics2d_native_world_raycast_closest(int worldHandle, float x1, float y1, float x2, float y2);
int physics2d_native_world_get_raycast_shape_handle(int worldHandle);
float physics2d_native_world_get_raycast_point_x(int worldHandle);
float physics2d_native_world_get_raycast_point_y(int worldHandle);
float physics2d_native_world_get_raycast_normal_x(int worldHandle);
float physics2d_native_world_get_raycast_normal_y(int worldHandle);
float physics2d_native_world_get_raycast_fraction(int worldHandle);
float physics2d_native_world_get_raycast_distance(int worldHandle);

int physics2d_native_world_get_begin_contact_count(int worldHandle);
int physics2d_native_world_get_begin_contact_shape_a(int worldHandle, int index);
int physics2d_native_world_get_begin_contact_shape_b(int worldHandle, int index);
float physics2d_native_world_get_begin_contact_point_x(int worldHandle, int index);
float physics2d_native_world_get_begin_contact_point_y(int worldHandle, int index);
float physics2d_native_world_get_begin_contact_normal_x(int worldHandle, int index);
float physics2d_native_world_get_begin_contact_normal_y(int worldHandle, int index);
int physics2d_native_world_get_begin_contact_point_count(int worldHandle, int index);
int physics2d_native_world_get_end_contact_count(int worldHandle);
int physics2d_native_world_get_end_contact_shape_a(int worldHandle, int index);
int physics2d_native_world_get_end_contact_shape_b(int worldHandle, int index);

#ifdef __cplusplus
}
#endif

#endif
