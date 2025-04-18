#if macro
package gxe._internal;

import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

private typedef ShortcutInfo =
{
	var name:String;
	var pos:Position;
}

private typedef DependencySlotInfo =
{
	var name:String;
	var pos:Position;
	var type:Type;
	var providerKind:String;
}

private typedef ProviderInfo =
{
	var name:String;
	var key:Null<String>;
	var pos:Position;
	var type:Type;
	var family:String;
}

private typedef ResolvedDependencyInfo =
{
	var slot:DependencySlotInfo;
	var provider:ProviderInfo;
}

private typedef MemberFieldInfo =
{
	var name:String;
	var key:Null<String>;
	var pos:Position;
	var type:ComplexType;
	var family:String;
	var autoShortcuts:Bool;
	var shortcuts:Array<ShortcutInfo>;
	var excludedShortcuts:Map<String, Bool>;
	var dependencySlots:Array<DependencySlotInfo>;
	var dependencySlotNames:Map<String, Bool>;
	var resolvedDependencies:Array<ResolvedDependencyInfo>;
}

private typedef DisplayFieldInfo =
{
	var name:String;
	var pos:Position;
	var type:ComplexType;
	var resolvedType:Type;
	var is3D:Bool;
}

private typedef DisplaySyncInfo =
{
	var display:DisplayFieldInfo;
	var transformProvider:Null<ProviderInfo>;
	var bodyProvider:Null<ProviderInfo>;
	var displayStateProvider:Null<ProviderInfo>;
	var lifeProvider:Null<ProviderInfo>;
}

private typedef ConvenienceAccessorInfo =
{
	var name:String;
	var pos:Position;
	var type:ComplexType;
	var getter:Expr;
	var setter:Expr;
}

class GameObjectBuilder
{
	public static function build():Array<Field>
	{
		var fields = Context.getBuildFields();
		validateUnsupportedBindUsage(fields);

		var memberFields = collectMemberFields(fields);
		var displayField = collectDisplayField(fields);
		if (memberFields.length == 0 && displayField == null) return fields;
		var inheritedProviders = collectInheritedProviders(memberFields, displayField);
		var providers = buildProviders(memberFields, displayField, inheritedProviders);

		validateMemberKeys(memberFields, displayField);
		resolveDependencies(memberFields, providers, displayField);
		validateDependencyGraph(memberFields);
		var displaySync = buildDisplaySyncInfo(displayField, providers);

		var shortcutSurface = hasShortcutSurfaceMeta();
		validateShortcutSurfaceUsage(fields, shortcutSurface);
		if (!shortcutSurface)
		{
			patchConvenienceAccessors(fields, memberFields, providers);
		}
		patchForwardMethods(fields, memberFields);
		if (shortcutSurface)
		{
			patchShortcuts(fields, memberFields);
		}

		patchConstructor(fields, memberFields);
		patchUpdate(fields, memberFields, displaySync);
		patchDestroy(fields, memberFields, displayField);
		return fields;
	}

	private static function validateUnsupportedBindUsage(fields:Array<Field>):Void
	{
		for (field in fields)
		{
			if (field.meta == null) continue;
			for (meta in field.meta)
			{
				if (meta.name == ":bind" || meta.name == "bind")
				{
					Context.error("@:bind is no longer supported. Use autowired typed dependency fields instead.", meta.pos);
				}
			}
		}
	}

	private static function collectMemberFields(fields:Array<Field>):Array<MemberFieldInfo>
	{
		var memberFields:Array<MemberFieldInfo> = [];

		for (field in fields)
		{
			var hasMember = hasMemberMeta(field);
			var hasDisplay = hasDisplayMeta(field);
			if (!hasMember) continue;
			if (hasDisplay)
			{
				Context.error("A field cannot use both @:member and @:display.", field.pos);
			}
			if (field.access != null && field.access.indexOf(AStatic) >= 0)
			{
				Context.error("@:member fields cannot be static.", field.pos);
			}

			switch (field.kind)
			{
				case FVar(type, expr):
					if (type == null)
					{
						Context.error("@:member fields need an explicit member type.", field.pos);
					}
					if (expr == null)
					{
						field.kind = FVar(type, defaultConstructExpr(type, field.pos));
					}
				case FProp(_, _, type, expr):
					if (type == null)
					{
						Context.error("@:member properties need an explicit member type.", field.pos);
					}
					if (expr == null)
					{
						field.kind = FProp("default", "null", type, defaultConstructExpr(type, field.pos));
					}
				default:
					Context.error("@:member can only be used on variable or property fields.", field.pos);
			}

			memberFields.push({
				name: field.name,
				key: parseMemberKey(field),
				pos: field.pos,
				type: extractFieldType(field),
				family: resolveMemberFamily(extractFieldType(field), field.pos),
				autoShortcuts: !hasMeta(field, [":noShortcut", "noShortcut"]),
				shortcuts: parseShortcutMeta(field),
				excludedShortcuts: parseShortcutExcludeMeta(field),
				dependencySlots: [],
				dependencySlotNames: new Map<String, Bool>(),
				resolvedDependencies: []
			});
		}

		return memberFields;
	}

	private static function collectDisplayField(fields:Array<Field>):Null<DisplayFieldInfo>
	{
		var displayField:Null<DisplayFieldInfo> = null;

		for (field in fields)
		{
			var hasDisplay = hasDisplayMeta(field);
			var hasMember = hasMemberMeta(field);
			if (!hasDisplay) continue;
			if (hasMember)
			{
				Context.error("A field cannot use both @:member and @:display.", field.pos);
			}
			if (displayField != null)
			{
				Context.error("Only one @:display field is allowed per GameObject.", field.pos);
			}
			if (field.access != null && field.access.indexOf(AStatic) >= 0)
			{
				Context.error("@:display fields cannot be static.", field.pos);
			}

			var type = extractFieldTypeWithInit(field, "@:display");
			var resolvedType = Context.resolveType(type, field.pos);
			var displayKind = resolveDisplayKind(resolvedType, field.pos);
			displayField = {
				name: field.name,
				pos: field.pos,
				type: type,
				resolvedType: resolvedType,
				is3D: displayKind == "display3d"
			};
		}

		return displayField;
	}

	private static function validateMemberKeys(memberFields:Array<MemberFieldInfo>, displayField:Null<DisplayFieldInfo>):Void
	{
		var byName = new Map<String, MemberFieldInfo>();
		var byKey = new Map<String, MemberFieldInfo>();

		for (member in memberFields)
		{
			byName.set(member.name, member);
		}

		for (member in memberFields)
		{
			if (member.key == null || member.key.length == 0) continue;

			var existingKeyOwner = byKey.get(member.key);
			if (existingKeyOwner != null && existingKeyOwner != member)
			{
				Context.error("Duplicate @:member key '" + member.key + "'.", member.pos);
			}

			var collidingNameOwner = byName.get(member.key);
			if (collidingNameOwner != null && collidingNameOwner != member)
			{
				Context.error("Member key '" + member.key + "' conflicts with declared member '" + collidingNameOwner.name + "'.", member.pos);
			}

			if (displayField != null && displayField.name == member.key)
			{
				Context.error("Member key '" + member.key + "' conflicts with @:display field '" + displayField.name + "'.", member.pos);
			}

			byKey.set(member.key, member);
		}
	}

	private static function resolveDependencies(memberFields:Array<MemberFieldInfo>, providers:Array<ProviderInfo>, displayField:Null<DisplayFieldInfo>):Void
	{
		for (member in memberFields)
		{
			var classType = resolveClassType(Context.resolveType(member.type, member.pos), member.pos, "@:member fields need a concrete class type.");
			var dependencySlots = collectDependencySlots(classType, displayField);
			member.dependencySlots = dependencySlots;
			member.dependencySlotNames = new Map<String, Bool>();
			member.resolvedDependencies = [];

			for (slot in dependencySlots)
			{
				member.dependencySlotNames.set(slot.name, true);

				member.resolvedDependencies.push({
					slot: slot,
					provider: resolveProviderForSlot(member, slot, providers)
				});
			}
		}
	}

	private static function buildProviders(memberFields:Array<MemberFieldInfo>, displayField:Null<DisplayFieldInfo>, inheritedProviders:Array<ProviderInfo>):Array<ProviderInfo>
	{
		var providers:Array<ProviderInfo> = [];
		var reservedIdentifiers = new Map<String, Bool>();

		for (member in memberFields)
		{
			var provider = {
				name: member.name,
				key: member.key,
				pos: member.pos,
				type: Context.resolveType(member.type, member.pos),
				family: member.family
			};
			providers.push(provider);
			reserveProviderIdentifiers(reservedIdentifiers, provider);
		}

		if (displayField != null)
		{
			var provider = {
				name: displayField.name,
				key: null,
				pos: displayField.pos,
				type: displayField.resolvedType,
				family: "display"
			};
			providers.push(provider);
			reserveProviderIdentifiers(reservedIdentifiers, provider);
		}

		for (provider in inheritedProviders)
		{
			if (providerIdentifierReserved(reservedIdentifiers, provider)) continue;
			providers.push(provider);
			reserveProviderIdentifiers(reservedIdentifiers, provider);
		}

		return providers;
	}

	private static function collectInheritedProviders(memberFields:Array<MemberFieldInfo>, displayField:Null<DisplayFieldInfo>):Array<ProviderInfo>
	{
		var reservedIdentifiers = new Map<String, Bool>();
		for (member in memberFields)
		{
			reservedIdentifiers.set(member.name, true);
			if (member.key != null && member.key.length > 0) reservedIdentifiers.set(member.key, true);
		}
		if (displayField != null) reservedIdentifiers.set(displayField.name, true);

		var providers:Array<ProviderInfo> = [];
		var superClass = Context.getLocalClass().get().superClass;
		while (superClass != null)
		{
			collectDeclaredProvidersFromClass(superClass.t.get(), providers, reservedIdentifiers);
			superClass = superClass.t.get().superClass;
		}

		return providers;
	}

	private static function collectDeclaredProvidersFromClass(classType:ClassType, providers:Array<ProviderInfo>, reservedIdentifiers:Map<String, Bool>):Void
	{
		for (field in classType.fields.get())
		{
			var provider = providerFromClassField(field);
			if (provider == null) continue;
			if (providerIdentifierReserved(reservedIdentifiers, provider)) continue;
			providers.push(provider);
			reserveProviderIdentifiers(reservedIdentifiers, provider);
		}
	}

	private static function providerFromClassField(field:ClassField):Null<ProviderInfo>
	{
		if (hasClassFieldMeta(field, [":member", "member"]))
		{
			return {
				name: field.name,
				key: parseMemberKeyFromClassField(field),
				pos: field.pos,
				type: field.type,
				family: classifyDependencyKind(field.type, field.pos)
			};
		}

		if (hasClassFieldMeta(field, [":display", "display"]))
		{
			return {
				name: field.name,
				key: null,
				pos: field.pos,
				type: field.type,
				family: "display"
			};
		}

		return null;
	}

	private static function reserveProviderIdentifiers(reservedIdentifiers:Map<String, Bool>, provider:ProviderInfo):Void
	{
		reservedIdentifiers.set(provider.name, true);
		if (provider.key != null && provider.key.length > 0) reservedIdentifiers.set(provider.key, true);
	}

	private static function providerIdentifierReserved(reservedIdentifiers:Map<String, Bool>, provider:ProviderInfo):Bool
	{
		if (reservedIdentifiers.exists(provider.name)) return true;
		return provider.key != null && provider.key.length > 0 && reservedIdentifiers.exists(provider.key);
	}

	private static function validateDependencyGraph(memberFields:Array<MemberFieldInfo>):Void
	{
		var byName = new Map<String, MemberFieldInfo>();
		var visitState = new Map<String, Int>();
		var stack:Array<MemberFieldInfo> = [];

		for (member in memberFields)
		{
			byName.set(member.name, member);
		}

		for (member in memberFields)
		{
			validateDependencyGraphMember(member, byName, visitState, stack);
		}
	}

	private static function validateDependencyGraphMember(
		member:MemberFieldInfo,
		byName:Map<String, MemberFieldInfo>,
		visitState:Map<String, Int>,
		stack:Array<MemberFieldInfo>
	):Void
	{
		var currentState = visitState.get(member.name);
		if (currentState == 2) return;

		if (currentState == 1)
		{
			Context.error("Circular member dependency detected: " + describeCycle(stack, member.name) + ".", member.pos);
		}

		visitState.set(member.name, 1);
		stack.push(member);

		for (dependency in member.resolvedDependencies)
		{
			if (dependency.provider.family != "member") continue;
			var providerMember = byName.get(dependency.provider.name);
			if (providerMember == null) continue;

			var providerState = visitState.get(providerMember.name);
			if (providerState == 1)
			{
				Context.error("Circular member dependency detected: " + describeCycle(stack, providerMember.name) + ".", dependency.slot.pos);
			}

			validateDependencyGraphMember(providerMember, byName, visitState, stack);
		}

		stack.pop();
		visitState.set(member.name, 2);
	}

	private static function describeCycle(stack:Array<MemberFieldInfo>, repeatedName:String):String
	{
		var startIndex = 0;
		while (startIndex < stack.length && stack[startIndex].name != repeatedName)
		{
			startIndex++;
		}

		var labels:Array<String> = [];
		for (index in startIndex...stack.length)
		{
			labels.push(stack[index].name);
		}
		labels.push(repeatedName);
		return labels.join(" -> ");
	}

	private static function collectDependencySlots(classType:ClassType, displayField:Null<DisplayFieldInfo>):Array<DependencySlotInfo>
	{
		var byName = new Map<String, DependencySlotInfo>();
		var seen = new Map<String, Bool>();
		collectDependencySlotsInto(classType, displayField, byName, seen);

		var slots:Array<DependencySlotInfo> = [];
		for (slot in byName)
		{
			slots.push(slot);
		}
		slots.sort(function(a:DependencySlotInfo, b:DependencySlotInfo):Int
		{
			return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
		});
		return slots;
	}

	private static function collectDependencySlotsInto(classType:ClassType, displayField:Null<DisplayFieldInfo>, byName:Map<String, DependencySlotInfo>, seen:Map<String, Bool>):Void
	{
		for (field in classType.fields.get())
		{
			if (seen.exists(field.name)) continue;
			seen.set(field.name, true);

			if (!field.isPublic) continue;

			switch (field.kind)
			{
				case FMethod(_):
					continue;
				case FVar(_, write):
					if (write == AccNever || write == AccNo) continue;
			}

			var providerKind = classifyDependencyKind(field.type, field.pos);
			switch (providerKind)
			{
				case null:
					continue;
				default:
					byName.set(field.name, {
						name: field.name,
						pos: field.pos,
						type: field.type,
						providerKind: providerKind
					});
			}
		}

		if (classType.superClass != null)
		{
			collectDependencySlotsInto(classType.superClass.t.get(), displayField, byName, seen);
		}
	}

	private static function classifyDependencyKind(type:Type, pos:Position):Null<String>
	{
		var classType = tryResolveClassType(type);
		if (classType == null) return null;

		if (inheritsFrom(classType, ["gxe", "members"], "Member")) return "member";
		if (inheritsFrom(classType, ["gx", "display"], "DisplayObject")) return "display";
		if (inheritsFrom(classType, ["gxe", "display3d"], "DisplayObject3D")) return "display";
		return null;
	}

	private static function resolveProviderForSlot(member:MemberFieldInfo, slot:DependencySlotInfo, providers:Array<ProviderInfo>):ProviderInfo
	{
		var matchingProviders:Array<ProviderInfo> = [];
		for (provider in providers)
		{
			if (provider.family != slot.providerKind) continue;
			if (provider.family == "member" && provider.name == member.name) continue;
			if (!Context.unify(provider.type, slot.type)) continue;
			matchingProviders.push(provider);
		}

		for (provider in matchingProviders)
		{
			if (provider.key != null && provider.key == slot.name)
			{
				return provider;
			}
		}

		for (provider in matchingProviders)
		{
			if (provider.name == slot.name)
			{
				return provider;
			}
		}

		if (matchingProviders.length == 1)
		{
			return matchingProviders[0];
		}

		if (matchingProviders.length == 0)
		{
			Context.error("Unable to autowire '" + member.name + "." + slot.name + "'. No compatible " + providerKindLabel(slot.providerKind) + " provider was declared on this GameObject.", slot.pos);
		}

		Context.error("Unable to autowire '" + member.name + "." + slot.name + "' because multiple compatible " + providerKindLabel(slot.providerKind) + " providers were found: " + describeProviders(matchingProviders) + ".", slot.pos);
		return null;
	}

	private static function buildDisplaySyncInfo(displayField:Null<DisplayFieldInfo>, providers:Array<ProviderInfo>):Null<DisplaySyncInfo>
	{
		if (displayField == null) return null;

		return {
			display: displayField,
			bodyProvider: selectProvider(providers, "gxe.members.BodyState", "body", "member"),
			transformProvider: selectProvider(providers, "gxe.members.TransformState", "transform", "member"),
			displayStateProvider: selectProvider(providers, "gxe.members.DisplayState", "displayState", "member"),
			lifeProvider: selectProvider(providers, "gxe.members.LifeState", "life", "member")
		};
	}

	private static function selectProvider(providers:Array<ProviderInfo>, typePath:String, preferredName:String, family:String):Null<ProviderInfo>
	{
		var targetType = Context.getType(typePath);
		var matching:Array<ProviderInfo> = [];

		for (provider in providers)
		{
			if (provider.family != family) continue;
			var providerType = provider.type;
			if (!Context.unify(providerType, targetType)) continue;
			matching.push(provider);
		}

		if (matching.length == 0) return null;

		for (provider in matching)
		{
			if (provider.key != null && provider.key == preferredName) return provider;
		}

		for (provider in matching)
		{
			if (provider.name == preferredName) return provider;
		}

		if (matching.length == 1) return matching[0];

		Context.error("Unable to determine the display-sync provider for '" + preferredName + "'. Compatible providers were: " + describeProviders(matching) + ".", matching[0].pos);
		return null;
	}

	private static function patchShortcuts(fields:Array<Field>, memberFields:Array<MemberFieldInfo>):Void
	{
		var reservedNames = collectReservedNames(fields);
		var generatedNames = new Map<String, String>();

		for (member in memberFields)
		{
			var classType = resolveMemberClass(member.type, member.pos);
			var shortcuts = collectEffectiveShortcuts(member, classType);
			if (shortcuts.length == 0) continue;

			for (shortcut in shortcuts)
			{
				if (reservedNames.exists(shortcut.name)) continue;

				if (generatedNames.exists(shortcut.name))
				{
					Context.error("Shortcut '" + shortcut.name + "' is already generated from member '" + generatedNames.get(shortcut.name) + "'.", shortcut.pos);
				}

				var classField = findClassField(classType, shortcut.name);
				if (classField == null)
				{
					Context.error("Member '" + member.name + "' does not expose '" + shortcut.name + "'.", shortcut.pos);
				}

				for (generatedField in buildShortcutFields(member.name, classField, shortcut.pos))
				{
					fields.push(generatedField);
					reservedNames.set(generatedField.name, true);
				}
				generatedNames.set(shortcut.name, member.name);
			}
		}
	}

	private static function patchConvenienceAccessors(fields:Array<Field>, memberFields:Array<MemberFieldInfo>, providers:Array<ProviderInfo>):Void
	{
		var accessors = collectConvenienceAccessors(providers);
		if (accessors.length == 0) return;

		var reservedNames = collectReservedNames(fields);
		var localNames = new Map<String, Field>();
		for (field in fields)
		{
			localNames.set(field.name, field);
		}

		for (accessor in accessors)
		{
			var getterName = "get_" + accessor.name;
			var setterName = "set_" + accessor.name;
			var collisions = [accessor.name, getterName, setterName];
			for (name in collisions)
			{
				var existing = localNames.get(name);
				if (existing != null)
				{
					Context.error("Cannot generate the convenience accessor '" + accessor.name + "' because '" + name + "' is already declared on this GameObject. Remove or rename the authored field to use the generated accessor.", existing.pos);
				}
				if (reservedNames.exists(name))
				{
					continue;
				}
			}
			if (reservedNames.exists(accessor.name) || reservedNames.exists(getterName) || reservedNames.exists(setterName)) continue;

			fields.push({
				name: accessor.name,
				access: [APublic],
				kind: FProp("get", "set", accessor.type, null),
				pos: accessor.pos
			});
			fields.push({
				name: getterName,
				access: [APrivate, AInline],
				kind: FFun({
					args: [],
					expr: macro return $e{accessor.getter},
					params: [],
					ret: accessor.type
				}),
				pos: accessor.pos
			});
			fields.push({
				name: setterName,
				access: [APrivate, AInline],
				kind: FFun({
					args: [{ name: "value", type: accessor.type }],
					expr: macro return $e{
						{
							expr: EBinop(OpAssign, accessor.setter, macro value),
							pos: accessor.pos
						}
					},
					params: [],
					ret: accessor.type
				}),
				pos: accessor.pos
			});

			localNames.set(accessor.name, fields[fields.length - 3]);
			localNames.set(getterName, fields[fields.length - 2]);
			localNames.set(setterName, fields[fields.length - 1]);
		}
	}

	private static function patchForwardMethods(fields:Array<Field>, memberFields:Array<MemberFieldInfo>):Void
	{
		var reservedNames = collectReservedNames(fields);
		var localNames = new Map<String, Field>();
		for (field in fields)
		{
			localNames.set(field.name, field);
		}
		var generatedBy = new Map<String, String>();

		for (member in memberFields)
		{
			var classType = resolveMemberClass(member.type, member.pos);
			var forwardFields = collectForwardFields(classType);
			for (classField in forwardFields)
			{
				var existing = localNames.get(classField.name);
				if (existing != null)
				{
					Context.error("Cannot generate the forwarded method '" + classField.name + "' from member '" + member.name + "' because '" + classField.name + "' is already declared on this GameObject.", existing.pos);
				}
				if (reservedNames.exists(classField.name)) continue;
				if (generatedBy.exists(classField.name))
				{
					Context.error("Cannot generate the forwarded method '" + classField.name + "' from member '" + member.name + "' because it is already forwarded from member '" + generatedBy.get(classField.name) + "'.", classField.pos);
				}

				var generated = buildMethodShortcut(member.name, classField, classField.pos);
				fields.push(generated);
				localNames.set(generated.name, generated);
				generatedBy.set(generated.name, member.name);
			}
		}
	}

	private static function collectConvenienceAccessors(providers:Array<ProviderInfo>):Array<ConvenienceAccessorInfo>
	{
		var accessors:Array<ConvenienceAccessorInfo> = [];
		var bodyProvider = selectProvider(providers, "gxe.members.BodyState", "body", "member");
		var transformProvider = bodyProvider != null
			? bodyProvider
			: selectProvider(providers, "gxe.members.TransformState", "transform", "member");
		var displayStateProvider = selectProvider(providers, "gxe.members.DisplayState", "displayState", "member");

		if (transformProvider != null)
		{
			accessors.push(buildConvenienceAccessor("x", transformProvider.pos, macro : Float, buildFieldRef(transformProvider.name, "x", transformProvider.pos)));
			accessors.push(buildConvenienceAccessor("y", transformProvider.pos, macro : Float, buildFieldRef(transformProvider.name, "y", transformProvider.pos)));
			accessors.push(buildConvenienceAccessor("z", transformProvider.pos, macro : Float, buildFieldRef(transformProvider.name, "z", transformProvider.pos)));
		}

		if (bodyProvider != null)
		{
			accessors.push(buildConvenienceAccessor("angle", bodyProvider.pos, macro : Float, buildFieldRef(bodyProvider.name, "angle", bodyProvider.pos)));
			accessors.push(buildConvenienceAccessor("width", bodyProvider.pos, macro : Float, buildFieldRef(bodyProvider.name, "width", bodyProvider.pos)));
			accessors.push(buildConvenienceAccessor("height", bodyProvider.pos, macro : Float, buildFieldRef(bodyProvider.name, "height", bodyProvider.pos)));
			accessors.push(buildConvenienceAccessor("depth", bodyProvider.pos, macro : Float, buildFieldRef(bodyProvider.name, "depth", bodyProvider.pos)));
		}

		if (displayStateProvider != null)
		{
			accessors.push(buildConvenienceAccessor("visible", displayStateProvider.pos, macro : Bool, buildFieldRef(displayStateProvider.name, "visible", displayStateProvider.pos)));
			accessors.push(buildConvenienceAccessor("alpha", displayStateProvider.pos, macro : Float, buildFieldRef(displayStateProvider.name, "alpha", displayStateProvider.pos)));
		}

		return accessors;
	}

	private static function buildConvenienceAccessor(name:String, pos:Position, type:ComplexType, ref:Expr):ConvenienceAccessorInfo
	{
		return {
			name: name,
			pos: pos,
			type: type,
			getter: ref,
			setter: ref
		};
	}

	private static function collectEffectiveShortcuts(member:MemberFieldInfo, classType:ClassType):Array<ShortcutInfo>
	{
		var byName = new Map<String, ShortcutInfo>();

		if (member.autoShortcuts)
		{
			for (classField in collectAutoShortcutFields(classType))
			{
				if (member.dependencySlotNames.exists(classField.name)) continue;
				if (member.excludedShortcuts.exists(classField.name)) continue;
				byName.set(classField.name, {
					name: classField.name,
					pos: member.pos
				});
			}
		}

		for (shortcut in member.shortcuts)
		{
			if (member.dependencySlotNames.exists(shortcut.name))
			{
				Context.error("Shortcut '" + shortcut.name + "' on member '" + member.name + "' targets an autowired dependency slot and cannot be projected.", shortcut.pos);
			}
			if (member.excludedShortcuts.exists(shortcut.name)) continue;
			byName.set(shortcut.name, shortcut);
		}

		var shortcuts:Array<ShortcutInfo> = [];
		for (shortcut in byName)
		{
			shortcuts.push(shortcut);
		}
		shortcuts.sort(function(a:ShortcutInfo, b:ShortcutInfo):Int
		{
			return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
		});
		return shortcuts;
	}

	private static function patchConstructor(fields:Array<Field>, memberFields:Array<MemberFieldInfo>):Void
	{
		var constructor = findFunctionField(fields, "new");
		var wireExprs = buildAutowireExprs(memberFields);
		var attachExprs = buildAttachExprs(memberFields);

		if (wireExprs.length == 0 && attachExprs.length == 0) return;

		if (constructor == null)
		{
			fields.push({
				name: "new",
				access: [APublic],
				kind: FFun({
					args: [],
					expr: block([macro super()].concat(wireExprs).concat(attachExprs)),
					params: [],
					ret: null
				}),
				pos: Context.currentPos()
			});
			return;
		}

		var fun = extractFunction(constructor);
		var exprs = getBlockExprs(fun);
		var insertIndex = findSuperConstructorIndex(exprs);
		if (insertIndex < 0) insertIndex = -1;

		var offset = insertIndex + 1;
		for (expr in wireExprs)
		{
			exprs.insert(offset, expr);
			offset++;
		}
		for (expr in attachExprs)
		{
			exprs.insert(offset, expr);
			offset++;
		}
	}

	private static function patchUpdate(fields:Array<Field>, memberFields:Array<MemberFieldInfo>, displaySync:Null<DisplaySyncInfo>):Void
	{
		var memberExprs = buildMemberUpdateExprs(memberFields);
		var displayRefreshExprs = buildDisplayProviderRefreshExprs(memberFields);
		var displaySyncExpr = buildDisplaySyncExpr(displaySync);
		if (memberExprs.length == 0 && displayRefreshExprs.length == 0 && displaySyncExpr == null) return;

		var updateField = findFunctionField(fields, "update");
		var statements:Array<Expr> = [];
		for (expr in displayRefreshExprs)
		{
			statements.push(expr);
		}
		if (memberExprs.length > 0)
		{
			statements.push(macro if (this.active && this.exists)
			{
				$b{memberExprs}
			});
		}
		if (displaySyncExpr != null)
		{
			statements.push(displaySyncExpr);
		}
		var memberUpdateExpr = block(statements);

		if (updateField == null)
		{
			fields.push({
				name: "update",
				access: [APublic, AOverride],
				kind: FFun({
					args: [{ name: "elapsed", type: macro : Float }],
					expr: block([
						macro super.update(elapsed),
						memberUpdateExpr
					]),
					params: [],
					ret: null
				}),
				pos: Context.currentPos()
			});
			return;
		}

		addOverrideAccess(updateField);
		var fun = extractFunction(updateField);
		getBlockExprs(fun).push(memberUpdateExpr);
	}

	private static function patchDestroy(fields:Array<Field>, memberFields:Array<MemberFieldInfo>, displayField:Null<DisplayFieldInfo>):Void
	{
		var cleanupExprs = buildMemberReferenceCleanupExprs(memberFields);
		var destroyExprs = buildMemberDestroyExprs(memberFields);
		var displayDestroyExpr = buildDisplayDestroyExpr(displayField);
		if (cleanupExprs.length == 0 && destroyExprs.length == 0 && displayDestroyExpr == null) return;

		var allExprs = cleanupExprs.concat(destroyExprs);
		if (displayDestroyExpr != null) allExprs.push(displayDestroyExpr);

		var destroyField = findFunctionField(fields, "destroy");
		if (destroyField == null)
		{
			fields.push({
				name: "destroy",
				access: [APublic, AOverride],
				kind: FFun({
					args: [],
					expr: block([macro if (destroyed) return].concat(allExprs).concat([macro super.destroy()])),
					params: [],
					ret: null
				}),
				pos: Context.currentPos()
			});
			return;
		}

		addOverrideAccess(destroyField);
		var fun = extractFunction(destroyField);
		var exprs = getBlockExprs(fun);
		var insertIndex = findSuperDestroyIndex(exprs);
		if (insertIndex < 0) insertIndex = exprs.length;

		var offset = insertIndex;
		for (expr in allExprs)
		{
			exprs.insert(offset, expr);
			offset++;
		}
	}

	private static function buildAttachExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		return [for (member in memberFields)
			macro if ($i{member.name} != null) $i{member.name}.attachTo(cast this)
		];
	}

	private static function buildAutowireExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		var exprs:Array<Expr> = [];

		for (member in memberFields)
		{
			for (dependency in member.resolvedDependencies)
			{
				exprs.push(macro if ($i{member.name} != null) $e{
					{
						expr: EBinop(
							OpAssign,
							buildMemberFieldExpr(member.name, dependency.slot.name, dependency.slot.pos),
							macro $i{dependency.provider.name}
						),
						pos: dependency.slot.pos
					}
				});
			}
		}

		return exprs;
	}

	private static function buildMemberUpdateExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		var exprs:Array<Expr> = [];
		for (member in memberFields)
		{
			exprs.push(macro if ($i{member.name} != null && $i{member.name}.exists && $i{member.name}.active) $i{member.name}.update(elapsed));
		}
		return exprs;
	}

	private static function buildDisplayProviderRefreshExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		var exprs:Array<Expr> = [];

		for (member in memberFields)
		{
			for (dependency in member.resolvedDependencies)
			{
				if (dependency.provider.family != "display") continue;
				exprs.push(macro if ($i{member.name} != null) $e{
					{
						expr: EBinop(
							OpAssign,
							buildMemberFieldExpr(member.name, dependency.slot.name, dependency.slot.pos),
							macro $i{dependency.provider.name}
						),
						pos: dependency.slot.pos
					}
				});
			}
		}

		return exprs;
	}

	private static function buildDisplaySyncExpr(displaySync:Null<DisplaySyncInfo>):Null<Expr>
	{
		if (displaySync == null) return null;

		var displayName = displaySync.display.name;
		var bodyName = displaySync.bodyProvider != null ? displaySync.bodyProvider.name : null;
		var transformName = displaySync.bodyProvider != null
			? displaySync.bodyProvider.name
			: (displaySync.transformProvider != null ? displaySync.transformProvider.name : null);
		var displayStateName = displaySync.displayStateProvider != null ? displaySync.displayStateProvider.name : null;
		var lifeName = displaySync.lifeProvider != null ? displaySync.lifeProvider.name : null;

		var exprs:Array<Expr> = [];

		if (transformName != null)
		{
			exprs.push(macro $i{displayName}.x = $i{transformName}.x);
			exprs.push(macro $i{displayName}.y = $i{transformName}.y);
			if (displaySync.display.is3D)
			{
				exprs.push(macro $i{displayName}.z = $i{transformName}.z);
			}
		}

		if (bodyName != null)
		{
			if (displaySync.display.is3D)
			{
				exprs.push(macro $i{displayName}.rotationZ = $i{bodyName}.angle);
				exprs.push(macro $i{displayName}.scaleX = $i{bodyName}.width);
				exprs.push(macro $i{displayName}.scaleY = $i{bodyName}.height);
				exprs.push(macro $i{displayName}.scaleZ = $i{bodyName}.depth);
			}
			else
			{
				exprs.push(macro $i{displayName}.rotation = $i{bodyName}.angle);
				exprs.push(macro $i{displayName}.width = $i{bodyName}.width);
				exprs.push(macro $i{displayName}.height = $i{bodyName}.height);
			}
		}

		if (displayStateName != null)
		{
			exprs.push(macro $i{displayName}.alpha = $i{displayStateName}.alpha);
		}
		else
		{
			exprs.push(macro $i{displayName}.alpha = 1.0);
		}

		var visibleExpr:Expr = displayStateName != null ? macro $i{displayStateName}.visible : macro true;
		if (lifeName != null)
		{
			visibleExpr = macro $e{visibleExpr} && $i{lifeName}.alive;
		}
		visibleExpr = macro $e{visibleExpr} && this.exists;
		exprs.push(macro $i{displayName}.visible = $e{visibleExpr});

		return macro if ($i{displayName} != null)
		{
			$b{exprs}
		};
	}

	private static function buildMemberReferenceCleanupExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		var exprs:Array<Expr> = [];

		for (member in memberFields)
		{
			if (member.resolvedDependencies.length == 0) continue;

			var clearExprs:Array<Expr> = [];
			for (dependency in member.resolvedDependencies)
			{
				clearExprs.push(macro $e{
					{
						expr: EBinop(
							OpAssign,
							buildMemberFieldExpr(member.name, dependency.slot.name, dependency.slot.pos),
							macro null
						),
						pos: dependency.slot.pos
					}
				});
			}

			exprs.push(macro if ($i{member.name} != null)
			{
				$b{clearExprs}
			});
		}

		return exprs;
	}

	private static function buildMemberDestroyExprs(memberFields:Array<MemberFieldInfo>):Array<Expr>
	{
		var reversed = memberFields.copy();
		reversed.reverse();
		return [for (member in reversed)
			macro if ($i{member.name} != null) $i{member.name}.destroy()
		];
	}

	private static function buildDisplayDestroyExpr(displayField:Null<DisplayFieldInfo>):Null<Expr>
	{
		if (displayField == null) return null;
		return macro if ($i{displayField.name} != null)
		{
			$i{displayField.name}.removeFromParent();
			$i{displayField.name}.dispose();
		};
	}

	private static function extractFieldTypeWithInit(field:Field, metaLabel:String):ComplexType
	{
		return switch (field.kind)
		{
			case FVar(type, expr):
				if (type == null)
				{
					Context.error(metaLabel + " fields need an explicit type.", field.pos);
				}
				if (expr == null)
				{
					field.kind = FVar(type, defaultConstructExpr(type, field.pos));
				}
				type;
			case FProp(_, _, type, expr):
				if (type == null)
				{
					Context.error(metaLabel + " properties need an explicit type.", field.pos);
				}
				if (expr == null)
				{
					field.kind = FProp("default", "null", type, defaultConstructExpr(type, field.pos));
				}
				type;
			default:
				Context.error(metaLabel + " can only be used on variable or property fields.", field.pos);
		}
	}

	private static function defaultConstructExpr(type:ComplexType, pos:Position):Expr
	{
		return switch (type)
		{
			case TPath(path):
				{
					expr: ENew({
						name: path.name,
						pack: path.pack,
						sub: path.sub,
						params: []
					}, []),
					pos: pos
				};
			case TParent(inner):
				defaultConstructExpr(inner, pos);
			default:
				Context.error("Fields using compile-time composition need either an initializer or a simple concrete class type.", pos);
		}
	}

	private static function extractFieldType(field:Field):ComplexType
	{
		return switch (field.kind)
		{
			case FVar(type, _):
				type;
			case FProp(_, _, type, _):
				type;
			default:
				Context.error(field.name + " must carry a type.", field.pos);
		}
	}

	private static function hasMemberMeta(field:Field):Bool
	{
		return findMeta(field, [":member", "member"]) != null;
	}

	private static function hasDisplayMeta(field:Field):Bool
	{
		return findMeta(field, [":display", "display"]) != null;
	}

	private static function parseMemberKey(field:Field):Null<String>
	{
		var meta = findMeta(field, [":member", "member"]);
		if (meta == null) return null;
		if (meta.params == null || meta.params.length == 0) return null;
		if (meta.params.length != 1)
		{
			Context.error("@:member accepts at most one optional key, for example @:member(\"physics\").", meta.pos);
		}
		return extractShortcutName(meta.params[0]);
	}

	private static function parseMemberKeyFromClassField(field:ClassField):Null<String>
	{
		var meta = findClassFieldMeta(field, [":member", "member"]);
		if (meta == null) return null;
		if (meta.params == null || meta.params.length == 0) return null;
		if (meta.params.length != 1)
		{
			Context.error("@:member accepts at most one optional key, for example @:member(\"physics\").", meta.pos);
		}
		return extractShortcutName(meta.params[0]);
	}

	private static function parseShortcutMeta(field:Field):Array<ShortcutInfo>
	{
		var shortcuts:Array<ShortcutInfo> = [];
		if (field.meta == null) return shortcuts;

		for (meta in field.meta)
		{
			if (meta.name != ":shortcut" && meta.name != "shortcut") continue;
			for (param in meta.params)
			{
				shortcuts.push({
					name: extractShortcutName(param),
					pos: param.pos
				});
			}
		}

		return shortcuts;
	}

	private static function parseShortcutExcludeMeta(field:Field):Map<String, Bool>
	{
		var excluded = new Map<String, Bool>();
		if (field.meta == null) return excluded;

		for (meta in field.meta)
		{
			if (meta.name != ":shortcutExclude" && meta.name != "shortcutExclude") continue;
			for (param in meta.params)
			{
				excluded.set(extractShortcutName(param), true);
			}
		}

		return excluded;
	}

	private static function extractShortcutName(expr:Expr):String
	{
		return switch (expr.expr)
		{
			case EConst(CIdent(name)):
				name;
			case EConst(CString(name, _)):
				name;
			default:
				Context.error("Names must be bare identifiers or strings.", expr.pos);
		}
	}

	private static function hasMeta(field:Field, names:Array<String>):Bool
	{
		return findMeta(field, names) != null;
	}

	private static function findMeta(field:Field, names:Array<String>):Null<MetadataEntry>
	{
		if (field.meta == null) return null;
		for (meta in field.meta)
		{
			if (names.indexOf(meta.name) >= 0) return meta;
		}
		return null;
	}

	private static function hasClassFieldMeta(field:ClassField, names:Array<String>):Bool
	{
		return findClassFieldMeta(field, names) != null;
	}

	private static function findClassFieldMeta(field:ClassField, names:Array<String>):Null<MetadataEntry>
	{
		for (meta in field.meta.get())
		{
			if (names.indexOf(meta.name) >= 0) return meta;
		}
		return null;
	}

	private static function hasShortcutSurfaceMeta():Bool
	{
		var localClass = Context.getLocalClass().get();
		for (meta in localClass.meta.get())
		{
			if (meta.name == ":shortcutSurface" || meta.name == "shortcutSurface")
			{
				return true;
			}
		}
		return false;
	}

	private static function validateShortcutSurfaceUsage(fields:Array<Field>, shortcutSurface:Bool):Void
	{
		for (field in fields)
		{
			if (field.meta == null) continue;
			for (meta in field.meta)
			{
				var isShortcutMeta = meta.name == ":shortcut" || meta.name == "shortcut"
					|| meta.name == ":shortcutExclude" || meta.name == "shortcutExclude"
					|| meta.name == ":noShortcut" || meta.name == "noShortcut";
				if (!isShortcutMeta) continue;

				if (!shortcutSurface)
				{
					Context.error("Shortcut metadata can only be used on classes marked with @:shortcutSurface.", meta.pos);
				}
				if (!hasMemberMeta(field))
				{
					Context.error("Shortcut metadata can only be used on declared @:member fields.", meta.pos);
				}
			}
		}
	}

	private static function findFunctionField(fields:Array<Field>, name:String):Null<Field>
	{
		for (field in fields)
		{
			if (field.name != name) continue;
			switch (field.kind)
			{
				case FFun(_):
					return field;
				default:
					Context.error(name + " must be a function.", field.pos);
			}
		}
		return null;
	}

	private static function extractFunction(field:Field):Function
	{
		return switch (field.kind)
		{
			case FFun(fun):
				fun;
			default:
				Context.error(field.name + " must be a function.", field.pos);
		}
	}

	private static function getBlockExprs(fun:Function):Array<Expr>
	{
		if (fun.expr == null)
		{
			fun.expr = block([]);
		}

		return switch (fun.expr.expr)
		{
			case EBlock(exprs):
				exprs;
			default:
				var original = fun.expr;
				var exprs = [original];
				fun.expr = block(exprs, original.pos);
				exprs;
		}
	}

	private static function collectReservedNames(fields:Array<Field>):Map<String, Bool>
	{
		var reserved = new Map<String, Bool>();

		for (field in fields)
		{
			reserved.set(field.name, true);
		}

		var localClass = Context.getLocalClass().get();
		var superClass = localClass.superClass;
		while (superClass != null)
		{
			var superType = superClass.t.get();
			for (field in superType.fields.get())
			{
				reserved.set(field.name, true);
			}
			superClass = superType.superClass;
		}

		return reserved;
	}

	private static function resolveMemberClass(type:ComplexType, pos:Position):ClassType
	{
		return resolveClassType(Context.resolveType(type, pos), pos, "@:member shortcuts require a concrete class type.");
	}

	private static function resolveMemberFamily(type:ComplexType, pos:Position):String
	{
		var classType = resolveMemberClass(type, pos);
		if (inheritsFrom(classType, ["gxe", "members"], "Member")) return "member";

		Context.error("@:member fields must extend gxe.members.Member.", pos);
		return null;
	}

	private static function resolveDisplayKind(type:Type, pos:Position):String
	{
		var classType = resolveClassType(type, pos, "@:display fields need a concrete display type.");
		if (inheritsFrom(classType, ["gx", "display"], "DisplayObject")) return "display2d";
		if (inheritsFrom(classType, ["gxe", "display3d"], "DisplayObject3D")) return "display3d";

		Context.error("@:display fields must extend gx.display.DisplayObject or gxe.display3d.DisplayObject3D.", pos);
		return null;
	}

	private static function tryResolveClassType(type:Type):Null<ClassType>
	{
		return switch (TypeTools.followWithAbstracts(type))
		{
			case TInst(classRef, _):
				classRef.get();
			default:
				null;
		}
	}

	private static function resolveClassType(type:Type, pos:Position, errorMessage:String):ClassType
	{
		var classType = tryResolveClassType(type);
		if (classType == null)
		{
			Context.error(errorMessage, pos);
		}
		return classType;
	}

	private static function inheritsFrom(classType:ClassType, pack:Array<String>, name:String):Bool
	{
		var current:Null<ClassType> = classType;
		while (current != null)
		{
			if (current.name == name && samePack(current.pack, pack))
			{
				return true;
			}
			current = current.superClass != null ? current.superClass.t.get() : null;
		}
		return false;
	}

	private static function samePack(left:Array<String>, right:Array<String>):Bool
	{
		if (left.length != right.length) return false;
		for (index in 0...left.length)
		{
			if (left[index] != right[index]) return false;
		}
		return true;
	}

	private static function providerKindLabel(kind:String):String
	{
		return switch (kind)
		{
			case "member":
				"member";
			case "display":
				"display";
			default:
				kind;
		}
	}

	private static function describeProviders(providers:Array<ProviderInfo>):String
	{
		var labels:Array<String> = [];
		for (provider in providers)
		{
			var label = provider.name;
			if (provider.key != null) label += '(@:member("' + provider.key + '"))';
			labels.push(label);
		}
		return labels.join(", ");
	}

	private static function findClassField(classType:ClassType, name:String):Null<ClassField>
	{
		for (field in classType.fields.get())
		{
			if (field.name == name) return field;
		}

		return if (classType.superClass != null)
			findClassField(classType.superClass.t.get(), name)
		else
			null;
	}

	private static function collectAutoShortcutFields(classType:ClassType):Array<ClassField>
	{
		var byName = new Map<String, ClassField>();
		collectAutoShortcutFieldsInto(classType, byName);

		var fields:Array<ClassField> = [];
		for (field in byName)
		{
			fields.push(field);
		}
		fields.sort(function(a:ClassField, b:ClassField):Int
		{
			return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
		});
		return fields;
	}

	private static function collectForwardFields(classType:ClassType):Array<ClassField>
	{
		var byName = new Map<String, ClassField>();
		collectForwardFieldsInto(classType, byName);

		var fields:Array<ClassField> = [];
		for (field in byName)
		{
			fields.push(field);
		}
		fields.sort(function(a:ClassField, b:ClassField):Int
		{
			return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
		});
		return fields;
	}

	private static function collectAutoShortcutFieldsInto(classType:ClassType, byName:Map<String, ClassField>):Void
	{
		for (field in classType.fields.get())
		{
			if (byName.exists(field.name)) continue;
			if (!isEligibleAutoShortcutField(field)) continue;
			byName.set(field.name, field);
		}

		if (classType.superClass != null)
		{
			collectAutoShortcutFieldsInto(classType.superClass.t.get(), byName);
		}
	}

	private static function collectForwardFieldsInto(classType:ClassType, byName:Map<String, ClassField>):Void
	{
		for (field in classType.fields.get())
		{
			if (byName.exists(field.name)) continue;
			if (!field.isPublic) continue;
			if (!hasForwardMeta(field)) continue;

			switch (field.kind)
			{
				case FMethod(_):
					byName.set(field.name, field);
				case FVar(_, _):
					Context.error("@:forward is currently only supported on public methods.", field.pos);
			}
		}

		if (classType.superClass != null)
		{
			collectForwardFieldsInto(classType.superClass.t.get(), byName);
		}
	}

	private static function isEligibleAutoShortcutField(field:ClassField):Bool
	{
		if (!field.isPublic) return false;
		if (isReservedAutoShortcutName(field.name)) return false;
		if (hasShortcutIgnoreMeta(field)) return false;

		return switch (field.kind)
		{
			case FMethod(_):
				true;
			case FVar(read, write):
				read != AccNo || write != AccNo;
		}
	}

	private static function hasShortcutIgnoreMeta(field:ClassField):Bool
	{
		return field.meta.has(":noShortcut") || field.meta.has("noShortcut");
	}

	private static function hasForwardMeta(field:ClassField):Bool
	{
		return field.meta.has(":forward") || field.meta.has("forward");
	}

	private static function isReservedAutoShortcutName(name:String):Bool
	{
		return switch (name)
		{
			case "id", "active", "exists", "destroyed", "inner", "owner",
				"update", "destroy", "onAttach", "onDetach", "attachTo",
				"detachFromOwner", "removeFromOwner":
				true;
			default:
				false;
		}
	}

	private static function buildShortcutFields(memberName:String, classField:ClassField, pos:Position):Array<Field>
	{
		return switch (classField.kind)
		{
			case FMethod(_):
				[buildMethodShortcut(memberName, classField, pos)];
			case FVar(read, write):
				buildPropertyShortcut(memberName, classField, read, write, pos);
		}
	}

	private static function buildMethodShortcut(memberName:String, classField:ClassField, pos:Position):Field
	{
		var funcArgs:Array<FunctionArg> = [];
		var callArgs:Array<Expr> = [];
		var ret:ComplexType = null;
		var isVoid = false;

		switch (TypeTools.followWithAbstracts(classField.type))
		{
			case TFun(args, returnType):
				for (arg in args)
				{
					funcArgs.push({
						name: arg.name,
						type: TypeTools.toComplexType(arg.t),
						opt: arg.opt
					});
					callArgs.push(macro $i{arg.name});
				}
				isVoid = switch (TypeTools.followWithAbstracts(returnType))
				{
					case TAbstract(abstractRef, _):
						var abstractType = abstractRef.get();
						abstractType.pack.length == 0 && abstractType.name == "Void";
					default:
						false;
				};
				ret = TypeTools.toComplexType(returnType);
			default:
				Context.error("Method shortcut '" + classField.name + "' is not callable.", pos);
		}

		var callExpr:Expr = buildMemberCallExpr(memberName, classField.name, callArgs, pos);
		var body:Expr = isVoid ? callExpr : macro return $e{callExpr};

		return {
			name: classField.name,
			access: [APublic, AInline],
			kind: FFun({
				args: funcArgs,
				expr: body,
				params: [],
				ret: ret
			}),
			pos: pos
		};
	}

	private static function buildPropertyShortcut(memberName:String, classField:ClassField, read:VarAccess, write:VarAccess, pos:Position):Array<Field>
	{
		var type = TypeTools.toComplexType(classField.type);
		var readable = read != AccNever && read != AccNo;
		var writable = write != AccNever && write != AccNo;
		var fields:Array<Field> = [{
			name: classField.name,
			access: [APublic],
			kind: FProp(readable ? "get" : "never", writable ? "set" : "never", type, null),
			pos: pos
		}];

		if (readable)
		{
			fields.push({
				name: "get_" + classField.name,
				access: [APrivate, AInline],
				kind: FFun({
					args: [],
					expr: macro return $e{buildMemberFieldExpr(memberName, classField.name, pos)},
					params: [],
					ret: type
				}),
				pos: pos
			});
		}

		if (writable)
		{
			fields.push({
				name: "set_" + classField.name,
				access: [APrivate, AInline],
				kind: FFun({
					args: [{ name: "value", type: type }],
					expr: macro return $e{
						{
							expr: EBinop(OpAssign, buildMemberFieldExpr(memberName, classField.name, pos), macro value),
							pos: pos
						}
					},
					params: [],
					ret: type
				}),
				pos: pos
			});
		}

		return fields;
	}

	private static function buildMemberFieldExpr(memberName:String, fieldName:String, pos:Position):Expr
	{
		return {
			expr: EField(macro $i{memberName}, fieldName),
			pos: pos
		};
	}

	private static function buildFieldRef(ownerName:String, fieldName:String, pos:Position):Expr
	{
		return buildMemberFieldExpr(ownerName, fieldName, pos);
	}

	private static function buildMemberCallExpr(memberName:String, fieldName:String, args:Array<Expr>, pos:Position):Expr
	{
		return {
			expr: ECall(buildMemberFieldExpr(memberName, fieldName, pos), args),
			pos: pos
		};
	}

	private static function block(exprs:Array<Expr>, ?pos:Position):Expr
	{
		if (pos == null) pos = Context.currentPos();
		return {
			expr: EBlock(exprs),
			pos: pos
		};
	}

	private static function findSuperConstructorIndex(exprs:Array<Expr>):Int
	{
		for (index in 0...exprs.length)
		{
			if (isSuperConstructorCall(exprs[index])) return index;
		}
		return -1;
	}

	private static function findSuperDestroyIndex(exprs:Array<Expr>):Int
	{
		for (index in 0...exprs.length)
		{
			if (isSuperMethodCall(exprs[index], "destroy")) return index;
		}
		return -1;
	}

	private static function isSuperConstructorCall(expr:Expr):Bool
	{
		return switch (expr.expr)
		{
			case ECall(target, _):
				switch (target.expr)
				{
					case EConst(CIdent("super")):
						true;
					default:
						false;
				}
			default:
				false;
		}
	}

	private static function isSuperMethodCall(expr:Expr, methodName:String):Bool
	{
		return switch (expr.expr)
		{
			case ECall(target, _):
				switch (target.expr)
				{
					case EField(owner, name):
						name == methodName && switch (owner.expr)
						{
							case EConst(CIdent("super")):
								true;
							default:
								false;
						};
					default:
						false;
				}
			default:
				false;
		}
	}

	private static function addOverrideAccess(field:Field):Void
	{
		if (field.access == null) field.access = [];
		if (field.access.indexOf(AOverride) < 0) field.access.push(AOverride);
	}
}
#end
