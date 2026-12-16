#include <hxcpp.h>
#include <math.h>
#include <mutex>
#include <unordered_map>
#include <vector>
#include "NativeBox2D.h"
#include "box2d/box2d.h"

struct NativePhysicsContact
{
	int shapeA = 0;
	int shapeB = 0;
	float pointX = 0.0f;
	float pointY = 0.0f;
	float normalX = 0.0f;
	float normalY = 0.0f;
	int pointCount = 0;
};

struct NativePhysicsRaycast
{
	int shapeHandle = 0;
	float pointX = 0.0f;
	float pointY = 0.0f;
	float normalX = 0.0f;
	float normalY = 0.0f;
	float fraction = 0.0f;
	float distance = 0.0f;
	bool hit = false;
};

struct NativePhysicsBodyEntry
{
	int handle = 0;
	b2BodyId id = b2_nullBodyId;
};

struct NativePhysicsShapeEntry
{
	int handle = 0;
	int bodyHandle = 0;
	b2ShapeId id = b2_nullShapeId;
};

struct NativePhysicsWorldEntry
{
	int handle = 0;
	int nextBodyHandle = 1;
	int nextShapeHandle = 1;
	int subSteps = 4;
	b2WorldId id = b2_nullWorldId;
	std::unordered_map<int, NativePhysicsBodyEntry> bodies;
	std::unordered_map<int, NativePhysicsShapeEntry> shapes;
	std::unordered_map<uint64_t, int> bodyHandlesById;
	std::unordered_map<uint64_t, int> shapeHandlesById;
	std::vector<int> queryShapeHandles;
	std::vector<NativePhysicsContact> beginContacts;
	std::vector<NativePhysicsContact> endContacts;
	NativePhysicsRaycast raycast;
};

static std::mutex gNativePhysicsMutex;
static int gNextNativePhysicsWorldHandle = 1;
static std::unordered_map<int, NativePhysicsWorldEntry> gNativePhysicsWorlds;

static NativePhysicsWorldEntry* GetWorldEntry(int worldHandle)
{
	auto worldIt = gNativePhysicsWorlds.find(worldHandle);
	if (worldIt == gNativePhysicsWorlds.end())
	{
		return nullptr;
	}
	return &worldIt->second;
}

static NativePhysicsBodyEntry* GetBodyEntry(NativePhysicsWorldEntry* world, int bodyHandle)
{
	if (world == nullptr) return nullptr;
	auto bodyIt = world->bodies.find(bodyHandle);
	if (bodyIt == world->bodies.end())
	{
		return nullptr;
	}
	return &bodyIt->second;
}

static NativePhysicsShapeEntry* GetShapeEntry(NativePhysicsWorldEntry* world, int shapeHandle)
{
	if (world == nullptr) return nullptr;
	auto shapeIt = world->shapes.find(shapeHandle);
	if (shapeIt == world->shapes.end())
	{
		return nullptr;
	}
	return &shapeIt->second;
}

static b2BodyType ToNativeBodyType(int type)
{
	switch (type)
	{
		case 0: return b2_staticBody;
		case 1: return b2_kinematicBody;
		case 2: return b2_dynamicBody;
		default: return b2_dynamicBody;
	}
}

// Box2D has queries pass the filter of each shape, and World2D's find every shape. A game's bits are the lower 32, so
// above them every shape may be touched by a query, and has a category that a query looks for.
static const uint64_t QUERY_CATEGORY = 1ull << 32;
static const uint64_t SHAPE_CATEGORY = 1ull << 33;

static b2QueryFilter MakeDefaultQueryFilter()
{
	b2QueryFilter filter = b2DefaultQueryFilter();
	filter.categoryBits = QUERY_CATEGORY;
	filter.maskBits = SHAPE_CATEGORY;
	return filter;
}

static b2Filter MakeShapeFilter(int categoryBits, int maskBits, int groupIndex)
{
	b2Filter filter = b2DefaultFilter();
	filter.categoryBits = static_cast<uint64_t>(static_cast<uint32_t>(categoryBits)) | SHAPE_CATEGORY;
	filter.maskBits = static_cast<uint64_t>(static_cast<uint32_t>(maskBits)) | QUERY_CATEGORY;
	filter.groupIndex = groupIndex;
	return filter;
}

static int FindShapeHandle(const NativePhysicsWorldEntry* world, b2ShapeId shapeId)
{
	if (world == nullptr || B2_IS_NULL(shapeId))
	{
		return 0;
	}

	auto shapeIt = world->shapeHandlesById.find(b2StoreShapeId(shapeId));
	return shapeIt != world->shapeHandlesById.end() ? shapeIt->second : 0;
}

static void RemoveBodyShapeMappings(NativePhysicsWorldEntry* world, int bodyHandle)
{
	if (world == nullptr) return;

	for (auto shapeIt = world->shapes.begin(); shapeIt != world->shapes.end();)
	{
		if (shapeIt->second.bodyHandle == bodyHandle)
		{
			world->shapeHandlesById.erase(b2StoreShapeId(shapeIt->second.id));
			shapeIt = world->shapes.erase(shapeIt);
		}
		else
		{
			++shapeIt;
		}
	}
}

static bool QueryAABBCallback(b2ShapeId shapeId, void* context)
{
	NativePhysicsWorldEntry* world = static_cast<NativePhysicsWorldEntry*>(context);
	if (world == nullptr)
	{
		return false;
	}

	int shapeHandle = FindShapeHandle(world, shapeId);
	if (shapeHandle != 0)
	{
		world->queryShapeHandles.push_back(shapeHandle);
	}
	return true;
}

struct NativePickContext
{
	NativePhysicsWorldEntry* world = nullptr;
	float x = 0.0f;
	float y = 0.0f;
	int shapeHandle = 0;
};

static bool QueryPointCallback(b2ShapeId shapeId, void* context)
{
	NativePickContext* pick = static_cast<NativePickContext*>(context);
	if (pick == nullptr || pick->world == nullptr)
	{
		return false;
	}

	b2Vec2 point = { pick->x, pick->y };
	if (b2Shape_TestPoint(shapeId, point))
	{
		pick->shapeHandle = FindShapeHandle(pick->world, shapeId);
		return false;
	}

	return true;
}

extern "C"
{

int physics2d_native_world_create(float gravityX, float gravityY, bool allowSleep, bool continuousCollision, int subSteps)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);

	NativePhysicsWorldEntry world;
	world.handle = gNextNativePhysicsWorldHandle++;
	world.subSteps = subSteps > 0 ? subSteps : 4;

	b2WorldDef def = b2DefaultWorldDef();
	def.gravity = { gravityX, gravityY };
	def.enableSleep = allowSleep;
	def.enableContinuous = continuousCollision;
	world.id = b2CreateWorld(&def);

	gNativePhysicsWorlds[world.handle] = world;
	return world.handle;
}

void physics2d_native_world_destroy(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return;
	if (B2_IS_NON_NULL(world->id))
	{
		b2DestroyWorld(world->id);
	}
	gNativePhysicsWorlds.erase(worldHandle);
}

void physics2d_native_world_step(int worldHandle, float delta)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr || delta <= 0.0f) return;

	world->beginContacts.clear();
	world->endContacts.clear();
	b2World_Step(world->id, delta, world->subSteps);

	b2ContactEvents events = b2World_GetContactEvents(world->id);
	world->beginContacts.reserve(events.beginCount);
	for (int index = 0; index < events.beginCount; ++index)
	{
		const b2ContactBeginTouchEvent& event = events.beginEvents[index];
		NativePhysicsContact contact;
		contact.shapeA = FindShapeHandle(world, event.shapeIdA);
		contact.shapeB = FindShapeHandle(world, event.shapeIdB);
		contact.pointCount = event.manifold.pointCount;
		if (event.manifold.pointCount > 0)
		{
			contact.pointX = event.manifold.points[0].point.x;
			contact.pointY = event.manifold.points[0].point.y;
		}
		contact.normalX = event.manifold.normal.x;
		contact.normalY = event.manifold.normal.y;
		world->beginContacts.push_back(contact);
	}

	b2SensorEvents sensorEvents = b2World_GetSensorEvents(world->id);
	world->beginContacts.reserve(world->beginContacts.size() + sensorEvents.beginCount);
	for (int index = 0; index < sensorEvents.beginCount; ++index)
	{
		const b2SensorBeginTouchEvent& event = sensorEvents.beginEvents[index];
		NativePhysicsContact contact;
		contact.shapeA = FindShapeHandle(world, event.sensorShapeId);
		contact.shapeB = FindShapeHandle(world, event.visitorShapeId);
		world->beginContacts.push_back(contact);
	}

	world->endContacts.reserve(events.endCount);
	for (int index = 0; index < events.endCount; ++index)
	{
		const b2ContactEndTouchEvent& event = events.endEvents[index];
		NativePhysicsContact contact;
		contact.shapeA = FindShapeHandle(world, event.shapeIdA);
		contact.shapeB = FindShapeHandle(world, event.shapeIdB);
		world->endContacts.push_back(contact);
	}

	world->endContacts.reserve(world->endContacts.size() + sensorEvents.endCount);
	for (int index = 0; index < sensorEvents.endCount; ++index)
	{
		const b2SensorEndTouchEvent& event = sensorEvents.endEvents[index];
		NativePhysicsContact contact;
		if (b2Shape_IsValid(event.sensorShapeId))
		{
			contact.shapeA = FindShapeHandle(world, event.sensorShapeId);
		}
		if (b2Shape_IsValid(event.visitorShapeId))
		{
			contact.shapeB = FindShapeHandle(world, event.visitorShapeId);
		}
		world->endContacts.push_back(contact);
	}
}

void physics2d_native_world_set_gravity(int worldHandle, float gravityX, float gravityY)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return;
	b2World_SetGravity(world->id, { gravityX, gravityY });
}

int physics2d_native_body_create(int worldHandle, int type, float x, float y, float angle, float velocityX, float velocityY, float angularVelocity, float gravityScale, float linearDamping, float angularDamping, bool bullet, bool fixedRotation, bool sleepingAllowed, bool awake, bool enabled)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return 0;

	b2BodyDef def = b2DefaultBodyDef();
	def.type = ToNativeBodyType(type);
	def.position = { x, y };
	def.rotation = b2MakeRot(angle);
	def.linearVelocity = { velocityX, velocityY };
	def.angularVelocity = angularVelocity;
	def.gravityScale = gravityScale;
	def.linearDamping = linearDamping;
	def.angularDamping = angularDamping;
	def.enableSleep = sleepingAllowed;
	def.isAwake = awake;
	def.isEnabled = enabled;
	def.fixedRotation = fixedRotation;
	def.isBullet = bullet;

	b2BodyId bodyId = b2CreateBody(world->id, &def);
	int bodyHandle = world->nextBodyHandle++;

	NativePhysicsBodyEntry entry;
	entry.handle = bodyHandle;
	entry.id = bodyId;
	world->bodies[bodyHandle] = entry;
	world->bodyHandlesById[b2StoreBodyId(bodyId)] = bodyHandle;
	return bodyHandle;
}

void physics2d_native_body_destroy(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	NativePhysicsBodyEntry* body = GetBodyEntry(world, bodyHandle);
	if (world == nullptr || body == nullptr) return;

	RemoveBodyShapeMappings(world, bodyHandle);
	world->bodyHandlesById.erase(b2StoreBodyId(body->id));
	b2DestroyBody(body->id);
	world->bodies.erase(bodyHandle);
}

int physics2d_native_body_get_type(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? (int)b2Body_GetType(body->id) : 2;
}

void physics2d_native_body_set_type(int worldHandle, int bodyHandle, int type)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetType(body->id, ToNativeBodyType(type));
}

float physics2d_native_body_get_x(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetPosition(body->id).x : 0.0f;
}

float physics2d_native_body_get_y(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetPosition(body->id).y : 0.0f;
}

float physics2d_native_body_get_angle(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Rot_GetAngle(b2Body_GetRotation(body->id)) : 0.0f;
}

void physics2d_native_body_set_transform(int worldHandle, int bodyHandle, float x, float y, float angle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetTransform(body->id, { x, y }, b2MakeRot(angle));
}

float physics2d_native_body_get_velocity_x(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetLinearVelocity(body->id).x : 0.0f;
}

float physics2d_native_body_get_velocity_y(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetLinearVelocity(body->id).y : 0.0f;
}

void physics2d_native_body_set_linear_velocity(int worldHandle, int bodyHandle, float x, float y)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetLinearVelocity(body->id, { x, y });
}

float physics2d_native_body_get_angular_velocity(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetAngularVelocity(body->id) : 0.0f;
}

void physics2d_native_body_set_angular_velocity(int worldHandle, int bodyHandle, float angularVelocity)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetAngularVelocity(body->id, angularVelocity);
}

float physics2d_native_body_get_gravity_scale(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetGravityScale(body->id) : 1.0f;
}

void physics2d_native_body_set_gravity_scale(int worldHandle, int bodyHandle, float gravityScale)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetGravityScale(body->id, gravityScale);
}

float physics2d_native_body_get_linear_damping(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetLinearDamping(body->id) : 0.0f;
}

void physics2d_native_body_set_linear_damping(int worldHandle, int bodyHandle, float linearDamping)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetLinearDamping(body->id, linearDamping);
}

float physics2d_native_body_get_angular_damping(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetAngularDamping(body->id) : 0.0f;
}

void physics2d_native_body_set_angular_damping(int worldHandle, int bodyHandle, float angularDamping)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetAngularDamping(body->id, angularDamping);
}

bool physics2d_native_body_is_bullet(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_IsBullet(body->id) : false;
}

void physics2d_native_body_set_bullet(int worldHandle, int bodyHandle, bool bullet)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetBullet(body->id, bullet);
}

bool physics2d_native_body_is_fixed_rotation(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_IsFixedRotation(body->id) : false;
}

void physics2d_native_body_set_fixed_rotation(int worldHandle, int bodyHandle, bool fixedRotation)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetFixedRotation(body->id, fixedRotation);
}

bool physics2d_native_body_is_sleep_enabled(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_IsSleepEnabled(body->id) : true;
}

void physics2d_native_body_set_sleep_enabled(int worldHandle, int bodyHandle, bool sleepingAllowed)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_EnableSleep(body->id, sleepingAllowed);
}

bool physics2d_native_body_is_awake(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_IsAwake(body->id) : true;
}

void physics2d_native_body_set_awake(int worldHandle, int bodyHandle, bool awake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_SetAwake(body->id, awake);
}

bool physics2d_native_body_is_enabled(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_IsEnabled(body->id) : false;
}

void physics2d_native_body_set_enabled(int worldHandle, int bodyHandle, bool enabled)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	if (enabled) b2Body_Enable(body->id);
	else b2Body_Disable(body->id);
}

float physics2d_native_body_get_mass(int worldHandle, int bodyHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	return body != nullptr ? b2Body_GetMass(body->id) : 0.0f;
}

void physics2d_native_body_apply_force(int worldHandle, int bodyHandle, float forceX, float forceY, float pointX, float pointY, bool wake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_ApplyForce(body->id, { forceX, forceY }, { pointX, pointY }, wake);
}

void physics2d_native_body_apply_force_to_center(int worldHandle, int bodyHandle, float forceX, float forceY, bool wake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_ApplyForceToCenter(body->id, { forceX, forceY }, wake);
}

void physics2d_native_body_apply_impulse(int worldHandle, int bodyHandle, float impulseX, float impulseY, float pointX, float pointY, bool wake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_ApplyLinearImpulse(body->id, { impulseX, impulseY }, { pointX, pointY }, wake);
}

void physics2d_native_body_apply_impulse_to_center(int worldHandle, int bodyHandle, float impulseX, float impulseY, bool wake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_ApplyLinearImpulseToCenter(body->id, { impulseX, impulseY }, wake);
}

void physics2d_native_body_apply_torque(int worldHandle, int bodyHandle, float torque, bool wake)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsBodyEntry* body = GetBodyEntry(GetWorldEntry(worldHandle), bodyHandle);
	if (body == nullptr) return;
	b2Body_ApplyTorque(body->id, torque, wake);
}

static b2ShapeDef MakeShapeDef(float density, float friction, float restitution, bool sensor, int categoryBits, int maskBits, int groupIndex)
{
	b2ShapeDef def = b2DefaultShapeDef();
	def.density = density;
	def.material.friction = friction;
	def.material.restitution = restitution;
	def.isSensor = sensor;
	def.enableSensorEvents = true;
	def.enableContactEvents = true;
	def.filter = MakeShapeFilter(categoryBits, maskBits, groupIndex);
	return def;
}

int physics2d_native_shape_create_circle(int worldHandle, int bodyHandle, float radius, float offsetX, float offsetY, float density, float friction, float restitution, bool sensor, int categoryBits, int maskBits, int groupIndex)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	NativePhysicsBodyEntry* body = GetBodyEntry(world, bodyHandle);
	if (world == nullptr || body == nullptr) return 0;

	b2ShapeDef def = MakeShapeDef(density, friction, restitution, sensor, categoryBits, maskBits, groupIndex);
	b2Circle circle = { { offsetX, offsetY }, radius };
	b2ShapeId shapeId = b2CreateCircleShape(body->id, &def, &circle);
	int shapeHandle = world->nextShapeHandle++;

	NativePhysicsShapeEntry entry;
	entry.handle = shapeHandle;
	entry.bodyHandle = bodyHandle;
	entry.id = shapeId;
	world->shapes[shapeHandle] = entry;
	world->shapeHandlesById[b2StoreShapeId(shapeId)] = shapeHandle;
	return shapeHandle;
}

int physics2d_native_shape_create_box(int worldHandle, int bodyHandle, float width, float height, float offsetX, float offsetY, float rotation, float density, float friction, float restitution, bool sensor, int categoryBits, int maskBits, int groupIndex)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	NativePhysicsBodyEntry* body = GetBodyEntry(world, bodyHandle);
	if (world == nullptr || body == nullptr) return 0;

	b2ShapeDef def = MakeShapeDef(density, friction, restitution, sensor, categoryBits, maskBits, groupIndex);
	b2Polygon polygon = (offsetX == 0.0f && offsetY == 0.0f && rotation == 0.0f)
		? b2MakeBox(width * 0.5f, height * 0.5f)
		: b2MakeOffsetBox(width * 0.5f, height * 0.5f, { offsetX, offsetY }, b2MakeRot(rotation));
	b2ShapeId shapeId = b2CreatePolygonShape(body->id, &def, &polygon);
	int shapeHandle = world->nextShapeHandle++;

	NativePhysicsShapeEntry entry;
	entry.handle = shapeHandle;
	entry.bodyHandle = bodyHandle;
	entry.id = shapeId;
	world->shapes[shapeHandle] = entry;
	world->shapeHandlesById[b2StoreShapeId(shapeId)] = shapeHandle;
	return shapeHandle;
}

void physics2d_native_shape_destroy(int worldHandle, int shapeHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	NativePhysicsShapeEntry* shape = GetShapeEntry(world, shapeHandle);
	if (world == nullptr || shape == nullptr) return;

	world->shapeHandlesById.erase(b2StoreShapeId(shape->id));
	b2DestroyShape(shape->id, true);
	world->shapes.erase(shapeHandle);
}

void physics2d_native_shape_set_sensor(int worldHandle, int shapeHandle, bool sensor)
{
	(void)worldHandle;
	(void)shapeHandle;
	(void)sensor;
}

void physics2d_native_shape_set_filter(int worldHandle, int shapeHandle, int categoryBits, int maskBits, int groupIndex)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsShapeEntry* shape = GetShapeEntry(GetWorldEntry(worldHandle), shapeHandle);
	if (shape == nullptr) return;

	b2Shape_SetFilter(shape->id, MakeShapeFilter(categoryBits, maskBits, groupIndex));
}

void physics2d_native_shape_set_material(int worldHandle, int shapeHandle, float density, float friction, float restitution)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsShapeEntry* shape = GetShapeEntry(GetWorldEntry(worldHandle), shapeHandle);
	if (shape == nullptr) return;
	b2Shape_SetDensity(shape->id, density, true);
	b2Shape_SetFriction(shape->id, friction);
	b2Shape_SetRestitution(shape->id, restitution);
}

int physics2d_native_world_pick_shape_at(int worldHandle, float x, float y)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return 0;

	NativePickContext context;
	context.world = world;
	context.x = x;
	context.y = y;
	context.shapeHandle = 0;

	const float epsilon = 0.001f;
	b2AABB aabb = { { x - epsilon, y - epsilon }, { x + epsilon, y + epsilon } };
	b2World_OverlapAABB(world->id, aabb, MakeDefaultQueryFilter(), QueryPointCallback, &context);
	return context.shapeHandle;
}

int physics2d_native_world_query_aabb(int worldHandle, float x, float y, float width, float height)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return 0;

	world->queryShapeHandles.clear();
	b2AABB aabb = { { x, y }, { x + width, y + height } };
	b2World_OverlapAABB(world->id, aabb, MakeDefaultQueryFilter(), QueryAABBCallback, world);
	return static_cast<int>(world->queryShapeHandles.size());
}

int physics2d_native_world_get_query_shape_handle(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr || index < 0 || index >= static_cast<int>(world->queryShapeHandles.size())) return 0;
	return world->queryShapeHandles[index];
}

bool physics2d_native_world_raycast_closest(int worldHandle, float x1, float y1, float x2, float y2)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	if (world == nullptr) return false;

	world->raycast = NativePhysicsRaycast();
	b2Vec2 origin = { x1, y1 };
	b2Vec2 translation = { x2 - x1, y2 - y1 };
	b2RayResult result = b2World_CastRayClosest(world->id, origin, translation, MakeDefaultQueryFilter());
	if (!result.hit) return false;

	world->raycast.shapeHandle = FindShapeHandle(world, result.shapeId);
	world->raycast.pointX = result.point.x;
	world->raycast.pointY = result.point.y;
	world->raycast.normalX = result.normal.x;
	world->raycast.normalY = result.normal.y;
	world->raycast.fraction = result.fraction;
	float length = sqrtf(translation.x * translation.x + translation.y * translation.y);
	world->raycast.distance = length * result.fraction;
	world->raycast.hit = world->raycast.shapeHandle != 0;
	return world->raycast.hit;
}

int physics2d_native_world_get_raycast_shape_handle(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.shapeHandle : 0;
}

float physics2d_native_world_get_raycast_point_x(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.pointX : 0.0f;
}

float physics2d_native_world_get_raycast_point_y(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.pointY : 0.0f;
}

float physics2d_native_world_get_raycast_normal_x(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.normalX : 0.0f;
}

float physics2d_native_world_get_raycast_normal_y(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.normalY : 0.0f;
}

float physics2d_native_world_get_raycast_fraction(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.fraction : 0.0f;
}

float physics2d_native_world_get_raycast_distance(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? world->raycast.distance : 0.0f;
}

int physics2d_native_world_get_begin_contact_count(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? static_cast<int>(world->beginContacts.size()) : 0;
}

int physics2d_native_world_get_begin_contact_shape_a(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].shapeA : 0;
}

int physics2d_native_world_get_begin_contact_shape_b(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].shapeB : 0;
}

float physics2d_native_world_get_begin_contact_point_x(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].pointX : 0.0f;
}

float physics2d_native_world_get_begin_contact_point_y(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].pointY : 0.0f;
}

float physics2d_native_world_get_begin_contact_normal_x(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].normalX : 0.0f;
}

float physics2d_native_world_get_begin_contact_normal_y(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].normalY : 0.0f;
}

int physics2d_native_world_get_begin_contact_point_count(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->beginContacts.size()) ? world->beginContacts[index].pointCount : 0;
}

int physics2d_native_world_get_end_contact_count(int worldHandle)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr ? static_cast<int>(world->endContacts.size()) : 0;
}

int physics2d_native_world_get_end_contact_shape_a(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->endContacts.size()) ? world->endContacts[index].shapeA : 0;
}

int physics2d_native_world_get_end_contact_shape_b(int worldHandle, int index)
{
	std::lock_guard<std::mutex> lock(gNativePhysicsMutex);
	NativePhysicsWorldEntry* world = GetWorldEntry(worldHandle);
	return world != nullptr && index >= 0 && index < static_cast<int>(world->endContacts.size()) ? world->endContacts[index].shapeB : 0;
}

}
