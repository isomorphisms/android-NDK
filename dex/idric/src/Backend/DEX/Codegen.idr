module Backend.DEX.Codegen

import Backend.DEX.Encode
import Backend.DEX.Callback
import Backend.DEX.Capabilities
import Backend.DEX.Foreign
import Backend.DEX.NativeContract
import Backend.DEX.IR
import Backend.DEX.GeneratedOwner
import Backend.DEX.Lower
import Backend.DEX.Heap
import Backend.DEX.ManagedBoundary
import Backend.DEX.ManagedRunnable
import Backend.DEX.ManagedActivityField
import Backend.DEX.RuntimeArgs
import Backend.DEX.Unpack
import Backend.DEX.Smali
import Compiler.ANF
import Compiler.Common
import Core.Context
import Core.CompileExpr
import Core.Env
import Core.Name.Namespace
import Core.Options
import Core.Normalise
import Core.TT
import Data.String
import Data.List
import Idris.Syntax
import Libraries.Utils.Path
import System.File

%default covering

public export
backend_name : String
backend_name = "dex"

private
record ExportABI where
  constructor MkExportABI
  internal_name : Name
  method_name : String
  parameter_types : List FrameworkValueType
  result_type : FrameworkValueType
  effect : ForeignEffect

private
is_named_type : Name -> String -> String -> Bool
is_named_type name module_name basic =
  name == NS (mkNamespace module_name) (UN (Basic basic))

private
classify_value_type :
  List (Name, TypeReference) -> Term variables -> Either String FrameworkValueType
classify_value_type references (PrimVal _ (PrT Int32Type)) =
  Right (ExistingValue IntegerValue)
classify_value_type references (PrimVal _ (PrT Int64Type)) =
  Right LongValue
classify_value_type references (PrimVal _ (PrT StringType)) =
  Right (ExistingValue TextValue)
classify_value_type references (Ref _ (TyCon _) name) =
  if is_named_type name "Builtin" "Unit"
    then Right VoidValue
    else if is_named_type name "Prelude.Basics" "Bool"
      then Right (ExistingValue BooleanValue)
      else case lookup name references of
        Just descriptor => Right (ReferenceValue descriptor)
        Nothing =>
          Left ("source domain `" ++ show name ++
                "` has no validated external DEX descriptor")
classify_value_type references (PrimVal _ (PrT primitive_type)) =
  Left ("unsupported source primitive type `" ++ show primitive_type ++ "`")
classify_value_type references type =
  Left "unsupported applied or dependent source value type"

private
parse_source_signature :
  List (Name, TypeReference) -> Term variables ->
  Either String (List FrameworkValueType, FrameworkValueType, ForeignEffect)
parse_source_signature references
  (Bind _ world_name (Pi _ _ Explicit (PrimVal _ (PrT WorldType)))
    (App _ (Ref _ (TyCon _) result_name) result_type)) =
  if is_named_type result_name "PrimIO" "IORes"
    then do
      value_type <- classify_value_type references result_type
      Right ([], value_type, PrimitiveIOForeign)
    else Left "A DEX World parameter must be the trailing PrimIO World token"
parse_source_signature references
  (Bind _ argument_name (Pi _ multiplicity Explicit argument_type) scope) = do
    if isErased multiplicity
      then
        Left
          ("erased argument `" ++ show argument_name ++
           "` cannot be a DEX method parameter")
      else do
        argument_value_type <- classify_value_type references argument_type
        if argument_value_type == VoidValue
          then Left "Unit is not an ordinary DEX method parameter"
          else Right ()
        (remaining, result_type, effect) <- parse_source_signature references scope
        Right (argument_value_type :: remaining, result_type, effect)
parse_source_signature references (Bind _ argument_name (Pi _ _ _ argument_type) scope) =
  Left
    ("implicit argument `" ++ show argument_name ++
     "` is not supported at the DEX method boundary")
parse_source_signature references (App _ (Ref _ (TyCon _) name) result_type) =
  if is_named_type name "PrimIO" "IO"
    then do
      value_type <- classify_value_type references result_type
      Right ([], value_type, PrimitiveIOForeign)
    else Left ("unsupported applied source type `" ++ show name ++ "`")
parse_source_signature references result_type = do
  value_type <- classify_value_type references result_type
  Right ([], value_type, PureForeign)

private
resolve_export_abi :
  {auto c : Ref Ctxt Defs} ->
  List (Name, TypeReference) -> (Name, String) -> Core ExportABI
resolve_export_abi references (internal_name, method_name) = do
  definitions <- get Ctxt
  source_type <-
    case !(lookupTyExact internal_name (gamma definitions)) of
      Nothing =>
        throw
          (UserError
            ("Could not find source type of DEX export `" ++
             show internal_name ++ "`"))
      Just found => pure found
  normalised_type <- normalise definitions Env.empty source_type
  full_type <- toFullNames normalised_type
  case parse_source_signature references full_type of
    Left explanation =>
      throw
        (UserError
          ("dex rejected source ABI for `" ++ show internal_name ++
           "`: " ++ explanation ++
           ". DEX exports admit explicit Int32/Int64/Text/Bool or validated opaque " ++
           "references, with pure, IO, or PrimIO results; Unit is a void result."))
    Right (parameter_types, result_type, effect) =>
      case validate_method_name method_name of
        Left explanation => throw (UserError explanation)
        Right accepted =>
          pure (MkExportABI internal_name accepted parameter_types result_type effect)

private
lookup_anf_definition :
  Name ->
  List (Name, Administrative_Normal_Form_Definition) ->
  Maybe Administrative_Normal_Form_Definition
lookup_anf_definition requested [] = Nothing
lookup_anf_definition requested ((name, definition) :: rest) =
  if requested == name then Just definition else lookup_anf_definition requested rest

private
ordinary_function : List (Name, Administrative_Normal_Form_Definition) -> Name -> Bool
ordinary_function definitions name = case lookup_anf_definition name definitions of
  Just (Make_Administrative_Normal_Form_Function _ _) => True
  _ => False

-- Discover all named edges, including branches not taken on the build host.
-- A visited set terminates recursive and mutually recursive checked graphs.
mutual
  private
  named_calls : Administrative_Normal_Form -> List Name
  named_calls (Administrative_Normal_Form_Named_Function_Application _ _ name _) = [name]
  named_calls (Administrative_Normal_Form_Binding _ _ value body) =
    named_calls value ++ named_calls body
  named_calls (Administrative_Normal_Form_Constructor_Case _ _ branches fallback) =
    concatMap constructor_calls branches ++ maybe [] named_calls fallback
  named_calls (Administrative_Normal_Form_Constant_Case _ _ branches fallback) =
    concatMap constant_calls branches ++ maybe [] named_calls fallback
  named_calls (Administrative_Normal_Form_Partial_Application _ name _ _) = [name]
  named_calls _ = []

  private
  constructor_calls : Administrative_Normal_Form_Constructor_Alternative -> List Name
  constructor_calls (Make_Administrative_Normal_Form_Constructor_Alternative _ _ _ _ body) =
    named_calls body

  private
  constant_calls : Administrative_Normal_Form_Constant_Alternative -> List Name
  constant_calls (Make_Administrative_Normal_Form_Constant_Alternative _ body) = named_calls body

private
reachable_functions : List (Name, Administrative_Normal_Form_Definition) ->
  List Name -> List Name -> List Name
reachable_functions definitions [] visited = reverse visited
reachable_functions definitions (name :: pending) visited =
  if elem name visited then reachable_functions definitions pending visited
  else case lookup_anf_definition name definitions of
    Just (Make_Administrative_Normal_Form_Function _ body) =>
      reachable_functions definitions (pending ++ named_calls body) (name :: visited)
    _ => reachable_functions definitions pending (name :: visited)

-- Only concrete scalar helpers acquire a runtime-call ABI. Polymorphic
-- helpers retain checked specialization; heap values retain explicit refusal.
private
runtime_scalar : FrameworkValueType -> Bool
runtime_scalar (ExistingValue IntegerValue) = True
runtime_scalar (ExistingValue TextValue) = True
runtime_scalar (ExistingValue BooleanValue) = True
runtime_scalar _ = False

private
helper_abi : {auto c : Ref Ctxt Defs} -> Name -> String -> Core (Maybe ExportABI)
helper_abi name method = do
  definitions <- get Ctxt
  case !(lookupTyExact name (gamma definitions)) of
    Nothing => pure Nothing
    Just source_type => do
      normalized <- normalise definitions Env.empty source_type
      full <- toFullNames normalized
      case parse_source_signature [] full of
        Right (arguments, result, PureForeign) =>
          if all runtime_scalar arguments && runtime_scalar result
            then pure (Just (MkExportABI name method arguments result PureForeign))
            else pure Nothing
        _ => pure Nothing

private
discover_helpers : {auto c : Ref Ctxt Defs} -> List Name -> List ExportABI ->
  Int -> Core (List ExportABI)
discover_helpers [] exports next = pure []
discover_helpers (name :: rest) exports next =
  if elem name (map internal_name exports)
    then discover_helpers rest exports next
    else do
      let candidate = "_checked_" ++ show next
      if elem candidate (map method_name exports)
        then discover_helpers (name :: rest) exports (next + 1)
        else do
          found <- helper_abi name candidate
          more <- discover_helpers rest exports (next + 1)
          pure (maybe more (:: more) found)

-- Internal and external calls share typed invocation/placement operations.
-- Internal descriptions come from checked types rather than caller metadata.
private
scalar_cf_type : FrameworkValueType -> CFType
scalar_cf_type (ExistingValue TextValue) = CFString
scalar_cf_type _ = CFInt32

private
checked_invocation : ExportABI -> Maybe (Name, DEXForeign)
checked_invocation abi =
  if abi.effect == PureForeign && all runtime_scalar abi.parameter_types &&
     runtime_scalar abi.result_type
    then Just (abi.internal_name,
      MkDEXForeign PureForeign InvokeStatic
        (MkMethodReference (MkTypeReference "LIdric/Generated;") abi.method_name
          abi.parameter_types abi.result_type)
        (map scalar_cf_type abi.parameter_types) (scalar_cf_type abi.result_type))
    else Nothing

private
collect_dex_foreigns :
  List (Name, Administrative_Normal_Form_Definition) ->
  Either String (List (Name, DEXForeign))
collect_dex_foreigns [] = Right []
collect_dex_foreigns ((name, definition) :: rest) = do
  maybe_foreign <- foreign_from_definition definition
  more <- collect_dex_foreigns rest
  case maybe_foreign of
    Nothing => Right more
    Just foreign => Right ((name, foreign) :: more)

private
validate_external_domains :
  {auto c : Ref Ctxt Defs} ->
  List (Name, TypeReference) -> List (Name, TypeReference) ->
  Core (List (Name, TypeReference))
validate_external_domains [] accepted = pure accepted
validate_external_domains ((name, descriptor) :: rest) accepted = do
  definitions <- get Ctxt
  case !(lookupDefExact name (gamma definitions)) of
    Just (TCon Z _ _ flags _ _ _) =>
      if flags.external
        then pure ()
        else throw (UserError ("dex foreign domain `" ++ show name ++
                     "` is ordinary algebraic data, not an external reference"))
    _ => throw (UserError ("dex foreign domain `" ++ show name ++
                 "` is not a concrete checked external type"))
  case lookup name accepted of
    Just earlier =>
      if earlier == descriptor
        then validate_external_domains rest accepted
        else throw (UserError ("dex external domain `" ++ show name ++
                     "` has conflicting descriptors " ++ show earlier ++
                     " and " ++ show descriptor))
    Nothing => validate_external_domains rest ((name, descriptor) :: accepted)

private
resolve_external_domains :
  {auto c : Ref Ctxt Defs} ->
  List (Name, DEXForeign) -> Core (List (Name, TypeReference))
resolve_external_domains foreigns = do
  constraints <- case traverse (foreign_reference_constraints . snd) foreigns of
    Left explanation => throw (UserError explanation)
    Right groups => pure (concat groups)
  validate_external_domains constraints []

private
find_duplicate_name : List String -> Maybe String
find_duplicate_name [] = Nothing
find_duplicate_name (name :: rest) =
  if elem name rest then Just name else find_duplicate_name rest

private
validate_exports : List ExportABI -> Either String ()
validate_exports [] =
  Left
    ("No functions selected. Add %export \"dex:<method_name>\" to an " ++
     "explicit scalar or validated opaque-reference function.")
validate_exports exports =
  case find_duplicate_name (map method_name exports) of
    Nothing => Right ()
    Just duplicate => Left ("Duplicate generated DEX method name `" ++ duplicate ++ "`")

private
checked_activity_fields :
  {auto c : Ref Ctxt Defs} -> List (Name, TypeReference) -> List String ->
  Core (List ManagedActivityField, List String)
checked_activity_fields domains directives = do
  parsed <- case traverse parse_activity_field directives of
    Left explanation => throw (UserError ("dex rejected managed Activity field: " ++ explanation))
    Right fields => pure (catMaybes fields)
  if null parsed then pure ([], []) else do
    if not (elem "managed-exports" directives) ||
       not (any (\directive => words directive == ["extends", "Landroid/app/Activity;"]) directives)
      then throw (UserError "Managed Activity fields require managed-exports and an explicit Activity parent")
      else pure ()
    if length (nub (map field_name parsed)) /= length parsed ||
       length (nub (concatMap (\field => [field.getter, field.setter]) parsed)) /= 2 * length parsed
      then throw (UserError "Managed Activity field names and accessor endpoints must be unique")
      else pure ()
    receipts <- traverse validate parsed
    pure (parsed, receipts)
  where
    source_type : Name -> Nat -> Core ClosedTerm
    source_type name arity = do
      context <- get Ctxt
      case !(lookupDefExact name (gamma context)) of
        Just (ExternDef actual) => if actual == arity then pure ()
          else throw (UserError ("Managed Activity field endpoint has wrong checked arity: " ++ show name))
        _ => throw (UserError ("Managed Activity field endpoint must be a checked %extern: " ++ show name))
      Just original <- lookupTyExact name (gamma context)
        | Nothing => throw (UserError ("Missing managed Activity field source type: " ++ show name))
      normalised <- normalise context Env.empty original
      toFullNames normalised

    validate : ManagedActivityField -> Core String
    validate field = do
      read_type <- source_type field.getter 2
      write_type <- source_type field.setter 3
      (receiver, payload) <- case activity_field_getter_type read_type of
        Left explanation => throw (UserError (explanation ++ ": " ++ show field.getter))
        Right value => pure value
      (write_receiver, write_payload) <- case activity_field_setter_type write_type of
        Left explanation => throw (UserError (explanation ++ ": " ++ show field.setter))
        Right value => pure value
      if receiver /= write_receiver || lookup receiver domains /= Just (MkTypeReference "Landroid/app/Activity;")
        then throw (UserError "Managed Activity field accessors require the same validated Activity source receiver")
        else pure ()
      context <- get Ctxt
      if not !(convert context Env.empty payload write_payload)
        then throw (UserError "Managed Activity field getter and setter payload source types differ")
        else pure ()
      pure (field.field_name ++ "\t" ++ show receiver ++ "\t" ++ show payload ++ "\t" ++
        show field.getter ++ "\t" ++ show field.setter)

private
lower_exports :
  Name ->
  List (Name, DEXForeign) ->
  List ExportABI ->
  List (Name, Administrative_Normal_Form_Definition) ->
  Either String (List MethodPlan)
lower_exports integer_less_name foreigns [] definitions = Right []
lower_exports integer_less_name foreigns (selected :: rest) definitions = do
  definition <-
    case lookup_anf_definition selected.internal_name definitions of
      Nothing =>
        Left
          ("No checked ANF definition was produced for DEX export `" ++
           show selected.internal_name ++ "`")
      Just found => Right found
  -- Select from the actual checked call graph, never a browser/module name.
  -- Unsupported unpack forms remain errors in this same DEX backend; they
  -- do not retry another compiler or replace the source with a predicate.
  method <-
    if selected.effect == PureForeign &&
       requires_unpack_lowering selected.internal_name definitions
      then lower_unpack_method definitions selected.effect selected.internal_name
             selected.method_name selected.parameter_types selected.result_type definition
      else lower_method integer_less_name foreigns definitions selected.effect
             (show selected.internal_name) selected.method_name
             selected.parameter_types selected.result_type definition
  if method.parameter_count /= cast (length selected.parameter_types)
    then
      Left
        ("Internal DEX ABI mismatch for `" ++ show selected.internal_name ++
         "`: source type has " ++ show (length selected.parameter_types) ++
         " parameters, ANF has " ++ show method.parameter_count)
    else Right ()
  more <- lower_exports integer_less_name foreigns rest definitions
  Right (method :: more)

private
render_checked_exports :
  List ExportABI -> List (Name, Administrative_Normal_Form_Definition) -> String
render_checked_exports [] definitions = ""
render_checked_exports (selected :: rest) definitions =
  let rendered =
        case lookup_anf_definition selected.internal_name definitions of
          Nothing => "<missing checked ANF>"
          Just definition => show definition
  in "export " ++ show selected.internal_name ++ " as " ++ selected.method_name ++
     "\n" ++ rendered ++ "\n\n" ++ render_checked_exports rest definitions

private
fully_qualified_export :
  {auto c : Ref Ctxt Defs} -> (Name, String) -> Core (Name, String)
fully_qualified_export (internal_name, method_name) = do
  qualified_name <- toFullNames internal_name
  pure (qualified_name, method_name)

private
managed_abis : Int -> List (Name, Administrative_Normal_Form_Definition) ->
  List (Name, (String, Int))
managed_abis next [] = []
managed_abis next ((name, definition) :: rest) =
  case definition of
    Make_Administrative_Normal_Form_Function arguments _ =>
      (name, ("__idricManaged" ++ show next, cast (length arguments))) :: managed_abis (next + 1) rest
    Make_Administrative_Normal_Form_Foreign_Function _ arguments _ =>
      (name, ("__idricManaged" ++ show next, cast (length arguments))) :: managed_abis (next + 1) rest
    _ => managed_abis next rest

private
managed_methods : Maybe (List (Name, Int)) -> List JNIService -> List (Name, DEXForeign) -> List (Name, (String, Int)) ->
  List (Name, Administrative_Normal_Form_Definition) -> Either String (List MethodPlan)
managed_methods indices services foreigns abis definitions = do
  (tail_names, tail_methods) <- heap_tail_methods_with_indices indices abis definitions
  ordinary_methods <- lower_remaining tail_names definitions
  Right (tail_methods ++ ordinary_methods)
  where
    lower_remaining : List Name -> List (Name, Administrative_Normal_Form_Definition) -> Either String (List MethodPlan)
    lower_remaining tail_names [] = Right []
    lower_remaining tail_names ((name, definition) :: rest) = do
      more <- lower_remaining tail_names rest
      if elem name tail_names then Right more else
        case lookup name abis of
          Nothing => Right more
          Just (method, arity) => do
            if arity > 255 then Left ("Managed DEX checked arity exceeds the invocation word limit: " ++ show name) else Right ()
            lowered <- case (case definition of
              Make_Administrative_Normal_Form_Foreign_Function {} => case lookup name foreigns of
                Just foreign => managed_foreign_bridge method foreign
                Nothing => heap_foreign_linked services method definition
              _ => heap_method_with_indices indices abis name method definition) of
                Left explanation => Left ("In " ++ show name ++ ": " ++ explanation)
                Right accepted => Right accepted
            Right (lowered :: more)

private
jni_library_initializer : JNILibrarySource -> MethodPlan
jni_library_initializer (JNIPathProperty property) = heap_native_loader property
jni_library_initializer (JNILibraryName name) = heap_named_native_loader name

private
managed_plan : String -> Maybe (JNILibrarySource, List JNIService) -> List ExportABI -> List Name ->
  List (Name, Administrative_Normal_Form_Definition) -> Either String FilePlan
managed_plan program_name native [entry] reachable definitions = do
  if entry.effect /= PrimitiveIOForeign || entry.result_type /= VoidValue ||
     not (null entry.parameter_types)
    then Left "Managed command execution requires one checked IO Unit entrypoint"
    else Right ()
  let live = filter (\definition => elem (fst definition) reachable) definitions
  let abis = managed_abis 0 live
  -- A supplied map describes available native services, not an instruction to
  -- load an otherwise unused library or retain every declaration in the map.
  let services = filter (\service => any (uses_service service.convention . snd) live) (maybe [] snd native)
  methods <- managed_methods Nothing services [] abis live
  (checked, arity) <- maybe (Left "Managed DEX entry has no checked body") Right (lookup entry.internal_name abis)
  -- Optimization may leave a zero-argument checked body returning its World
  -- closure. Reuse the qualified export bridge to saturate that closure;
  -- the source contract still permits exactly one IO Unit command.
  entry_bridge <- managed_export_bridge_arity entry.effect entry.method_name checked arity
    entry.parameter_types entry.result_type
  let native_methods = if null services then [] else
        maybe [] (\mapping => jni_library_initializer (fst mapping) :: map heap_native services) native
  let closure_targets = checked_closure_targets live
  let closure_abis = filter (\binding => elem (fst binding) closure_targets) abis
  let all_methods = methods ++ [heap_apply closure_abis, heap_match_failure,
        heap_exact_number False, heap_exact_number True, heap_character, heap_text_number, heap_text_compare,
        entry_bridge] ++ native_methods
  case find_duplicate_name (map method_name all_methods) of
    Just name => Left ("Managed JNI/generated method name collision: " ++ name)
    Nothing => Right ()
  let plan = MkFilePlan "LIdric/Generated;" all_methods
  let requirements = checked_runtime_requirements live
  attached <- if needs_runtime_arguments requirements
    then with_runtime_arguments program_name entry.method_name plan
    else with_runtime_entry entry.method_name plan
  let roots = ["main"] ++ if null native_methods then [] else ["<clinit>"]
  validate_runtime_dependencies attached.class_descriptor attached.methods
  Right ({ methods := retain_reachable_methods attached.class_descriptor roots attached.methods } attached)
  where
    uses_service : String -> Administrative_Normal_Form_Definition -> Bool
    uses_service convention (Make_Administrative_Normal_Form_Foreign_Function conventions _ _) = elem convention conventions
    uses_service _ _ = False
managed_plan _ _ _ _ _ = Left "Managed command execution requires exactly one IO export"

-- A deliberately small proof for private whole-body forwarders. No change
-- to exported definitions, the shared helper, branch joins or escaping uses.
private
forwards_application : Administrative_Normal_Form_Definition -> Bool
forwards_application (Make_Administrative_Normal_Form_Function [f, x]
    (Administrative_Normal_Form_Closure_Application _ Nothing
      (Administrative_Normal_Form_Local_Variable actual_f)
      (Administrative_Normal_Form_Local_Variable actual_x))) =
  f /= x && actual_f == f && actual_x == x
forwards_application _ = False

private
specialize_final : List Name -> List (Name, Administrative_Normal_Form_Definition) ->
  (Name, Administrative_Normal_Form_Definition) -> (Name, Administrative_Normal_Form_Definition)
specialize_final public_names graph original@(caller, Make_Administrative_Normal_Form_Function args
    (Administrative_Normal_Form_Binding _ slot
      (Administrative_Normal_Form_Partial_Application _ target 1 captures)
      (Administrative_Normal_Form_Named_Function_Application fc Nothing forwarder
        [Administrative_Normal_Form_Local_Variable supplied, last_argument]))) =
  if elem caller public_names || supplied /= slot ||
     elem (Administrative_Normal_Form_Local_Variable slot) (last_argument :: captures) ||
     not (maybe False forwards_application (lookup forwarder graph))
    then original
    else case lookup target graph of
      Just (Make_Administrative_Normal_Form_Function formal_args _) =>
        if length formal_args == S (length captures)
          then (caller, Make_Administrative_Normal_Form_Function args
            (Administrative_Normal_Form_Named_Function_Application fc Nothing target
              (captures ++ [last_argument])))
          else original
      _ => original
specialize_final _ _ original = original

-- Explicit qualification lane for checked heap semantics behind the existing
-- framework/scalar ABI. Ordinary source data never acquires a foreign ABI.
private
managed_exports_plan : Bool -> Bool -> List ManagedActivityField -> Maybe (JNILibrarySource, List JNIService) -> List (Name, DEXForeign) ->
  List ExportABI -> List Name -> List (Name, Administrative_Normal_Form_Definition) ->
  Either String FilePlan
managed_exports_plan indexed specialize fields native foreigns exports reachable definitions = do
  let graph = filter (\definition => elem (fst definition) reachable) definitions
  let live = if specialize then map (specialize_final (map internal_name exports) graph) graph else graph
  let abis = managed_abis 0 live ++ activity_field_abis fields
  -- Derive both the stored identities and the switch arms from one ordered set.
  let closure_targets = checked_closure_targets live
  let closure_abis = filter (\binding => elem (fst binding) closure_targets) abis
  let indices : Maybe (List (Name, Int)) = if indexed
        then Just (zip (map fst closure_abis) [0 .. cast (length closure_abis) - 1])
        else Nothing
  let application = if indexed then heap_indexed_apply closure_abis else heap_apply closure_abis
  methods <- managed_methods indices (maybe [] snd native) foreigns abis live
  bridges <- traverse (bridge abis) exports
  let native_methods = maybe [] (\mapping => jni_library_initializer (fst mapping) :: map heap_native (snd mapping)) native
  -- Public exports admit only checked scalars and opaque SDK references.
  -- Their managed closures originate in the same checked partial applications
  -- as command entries. Direct-call definitions need no dispatcher branch.
  let all_methods = methods ++ activity_field_methods fields ++ [application, heap_match_failure,
        heap_exact_number False, heap_exact_number True, heap_character, heap_text_number, heap_text_compare] ++ bridges ++ native_methods
  case find_duplicate_name (map method_name all_methods) of
    Just name => Left ("Managed framework/generated method name collision: " ++ name)
    Nothing => Right (MkFilePlan "LIdric/Generated;" all_methods)
  where
    bridge : List (Name, (String, Int)) -> ExportABI -> Either String MethodPlan
    bridge abis entry = do
      (checked, arity) <- maybe (Left ("Managed export has no checked body: " ++ show entry.internal_name))
        Right (lookup entry.internal_name abis)
      let expected : Int = cast (length entry.parameter_types) +
            if entry.effect == PrimitiveIOForeign then 1 else 0
      if arity < 0 || arity > expected
        then Left ("Managed export checked arity differs from its source ABI: " ++ show entry.internal_name)
        else managed_export_bridge_arity entry.effect entry.method_name checked arity entry.parameter_types entry.result_type

-- View-only unpack and scalar enum/numeric constructors already have their
-- checked lowering. A source list/option/record allocation requires the
-- managed object representation; discover it in the actual checked graph.
mutual
  private
  allocates_managed_constructor : Administrative_Normal_Form -> Bool
  allocates_managed_constructor (Administrative_Normal_Form_Constructor_Value _ _ info _ _) =
    case info of
      DATACON => True
      NIL => True
      CONS => True
      NOTHING => True
      JUST => True
      RECORD => True
      _ => False
  allocates_managed_constructor (Administrative_Normal_Form_Binding _ _ value body) =
    allocates_managed_constructor value || allocates_managed_constructor body
  allocates_managed_constructor (Administrative_Normal_Form_Constructor_Case _ _ alternatives fallback) =
    any constructor_allocates alternatives || maybe False allocates_managed_constructor fallback
  allocates_managed_constructor (Administrative_Normal_Form_Constant_Case _ _ alternatives fallback) =
    any constant_allocates alternatives || maybe False allocates_managed_constructor fallback
  allocates_managed_constructor _ = False

  private
  constructor_allocates : Administrative_Normal_Form_Constructor_Alternative -> Bool
  constructor_allocates (Make_Administrative_Normal_Form_Constructor_Alternative _ _ _ _ body) =
    allocates_managed_constructor body

  private
  constant_allocates : Administrative_Normal_Form_Constant_Alternative -> Bool
  constant_allocates (Make_Administrative_Normal_Form_Constant_Alternative _ body) =
    allocates_managed_constructor body

private
managed_constructor_definition : (Name, Administrative_Normal_Form_Definition) -> Bool
managed_constructor_definition (_, Make_Administrative_Normal_Form_Function _ body) =
  allocates_managed_constructor body
managed_constructor_definition _ = False

private
pure_text_abi : ExportABI -> Bool
pure_text_abi entry = entry.effect == PureForeign &&
  entry.parameter_types == [ExistingValue TextValue] &&
  entry.result_type == ExistingValue TextValue

private
world_service : (Name, Administrative_Normal_Form_Definition) -> Bool
world_service (_, Make_Administrative_Normal_Form_Foreign_Function _ arguments result) =
  any is_world arguments || is_io_result result
  where
    is_world : CFType -> Bool
    is_world CFWorld = True
    is_world _ = False

    is_io_result : CFType -> Bool
    is_io_result (CFIORes _) = True
    is_io_result _ = False
world_service _ = False

private
managed_text_plan : List ExportABI -> List Name ->
  List (Name, Administrative_Normal_Form_Definition) -> Either String FilePlan
managed_text_plan [entry] reachable definitions = do
  if not (pure_text_abi entry)
    then Left "Managed pure Text execution requires one checked Text to Text export"
    else Right ()
  let live = filter (\definition => elem (fst definition) reachable) definitions
  if any world_service live
    then Left "Managed pure Text execution cannot acquire an IO foreign service"
    else Right ()
  let abis = managed_abis 0 live
  (checked, arity) <- maybe (Left "Managed pure Text export has no checked body") Right
                       (lookup entry.internal_name abis)
  if arity /= 1
    then Left "Managed pure Text export source and ANF arity disagree"
    else Right ()
  methods <- managed_methods Nothing [] [] abis live
  let closure_targets = checked_closure_targets live
  let closure_abis = filter (\binding => elem (fst binding) closure_targets) abis
  let all_methods = methods ++ [heap_apply closure_abis, heap_match_failure,
        heap_exact_number False, heap_exact_number True, heap_character, heap_text_number, heap_text_compare,
        heap_text_entry entry.method_name checked]
  case find_duplicate_name (map method_name all_methods) of
    Just name => Left ("Managed pure Text/generated method name collision: " ++ name)
    Nothing => Right ()
  Right (MkFilePlan "LIdric/Generated;" all_methods)
managed_text_plan _ _ _ = Left "Managed pure Text execution requires exactly one export"

private
parse_jni_services : List String -> Either String (List JNIService)
parse_jni_services [] = Right []
parse_jni_services (line :: rest) = case words line of
  [] => parse_jni_services rest
  "library" :: _ => Left "JNI map repeats a library header"
  "library_property" :: _ => Left "JNI map repeats a library header"
  columns => do
    parsed <- parse_native_boundary_row columns
    if isPrefixOf (unpack "__idric") (unpack parsed.native_method_name) || parsed.native_method_name == "main"
      then Left "JNI method name is reserved for the checked runtime" else Right ()
    let service = MkJNIService parsed.native_convention parsed.native_method_name
          parsed.native_argument_types parsed.native_result_type parsed.declared_contract
    more <- parse_jni_services rest
    if any (\earlier => earlier.convention == service.convention || earlier.method_name == service.method_name) more
      then Left "JNI map repeats a convention or native method" else Right (service :: more)

private
load_jni_services : List String -> Core (Maybe (JNILibrarySource, List JNIService))
load_jni_services directives =
  case filter (\directive => isPrefixOf (unpack "jni-map=") (unpack directive)) directives of
    [] => pure Nothing
    [directive] => do
      let path = pack (drop 8 (unpack directive))
      contents <- Core.readFile path
      case lines contents of
        header :: rows => case parse_jni_library_header (words header) of
          Left explanation => throw (UserError ("dex rejected JNI map: " ++ explanation))
          Right library => case parse_jni_services rows of
            Left explanation => throw (UserError ("dex rejected JNI map: " ++ explanation))
            Right [] => throw (UserError "dex rejected empty JNI map")
            Right services => pure (Just (library, services))
        [] => throw (UserError "dex rejected empty JNI map")
    _ => throw (UserError "dex accepts exactly one explicit JNI map")

private
native_external_constraints : List JNIService ->
  List (Name, Administrative_Normal_Form_Definition) -> Either String (List (Name, TypeReference))
native_external_constraints services [] = Right []
native_external_constraints services ((name, definition) :: rest) = do
  current <- case definition of
    Make_Administrative_Normal_Form_Foreign_Function conventions arguments result =>
      case filter (\service => elem service.convention conventions) services of
        [] => Right []
        [service] => native_source_reference_constraints service.boundary_contract
          service.argument_types service.result_type arguments result
        _ => Left "Multiple JNI bindings select the same checked foreign declaration"
    _ => Right []
  more <- native_external_constraints services rest
  Right (current ++ more)

private
clear_candidate_outputs : String -> String -> Core ()
clear_candidate_outputs directory name = traverse_ clear
  [".dex", ".dex.plan", ".smali", ".captured-runnable.smali", ".runtime.tsv", ".field-types.tsv"]
  where
    clear : String -> Core ()
    clear extension = do
      let path = directory </> (name ++ extension)
      present <- coreLift (exists path)
      if present then do
        removed <- coreLift (removeFile path)
        case removed of
          Left error => throw (UserError ("Cannot invalidate stale DEX candidate " ++ path ++ ": " ++ show error))
          Right () => pure ()
        else pure ()

private
compile_dex :
  Ref Ctxt Defs -> Ref Syn SyntaxInfo ->
  (temporary_directory : String) -> (output_directory : String) ->
  ClosedTerm -> (requested_output_name : String) -> Core (Maybe String)
compile_dex definitions syntax temporary_directory output_directory
            term requested_output_name = do
  clear_candidate_outputs output_directory requested_output_name
  resolved_compile_data <-
    getCompileDataWith [backend_name] False Administrative_Normal_Form term
  qualified_exports <- traverse fully_qualified_export (exported resolved_compile_data)
  foreigns <-
    case collect_dex_foreigns (anf resolved_compile_data) of
      Left explanation =>
        throw (UserError ("dex rejected foreign declaration: " ++ explanation))
      Right accepted => pure accepted
  declared_directives <- getDirectives (Other backend_name)
  (generated_owner, directives) <- case select_generated_owner declared_directives of
    Left explanation => throw (UserError ("dex rejected generated owner: " ++ explanation))
    Right accepted => pure accepted
  let indexed = elem "experimental-indexed-closures" directives
  let specialize = elem "experimental-specialize-final" directives
  if specialize && not indexed
    then throw (UserError "experimental-specialize-final requires experimental-indexed-closures")
    else pure ()
  if indexed && not (elem "managed-exports" directives)
    then throw (UserError "experimental-indexed-closures requires managed-exports")
    else pure ()
  native_services <- load_jni_services directives
  framework_domains <- resolve_external_domains foreigns
  native_constraints <- case native_external_constraints (maybe [] snd native_services) (anf resolved_compile_data) of
    Left explanation => throw (UserError ("dex rejected native source declaration: " ++ explanation))
    Right accepted => pure accepted
  external_domains <- validate_external_domains native_constraints framework_domains
  (activity_fields, field_receipts) <- checked_activity_fields external_domains directives
  let checked_definitions = map (rewrite_activity_fields activity_fields) (anf resolved_compile_data)
  export_abis <- traverse (resolve_export_abi external_domains) qualified_exports
  let reachable = reachable_functions checked_definitions
                    (map internal_name export_abis) []
  let captures_runnable = any (\(name, foreign) => elem name reachable &&
        case foreign.operation of
          ManagedRunnableCapture => True
          _ => False) foreigns
  helpers <- discover_helpers
    (filter (ordinary_function checked_definitions) reachable) export_abis 0
  let compiled_abis = export_abis ++ helpers
  let calls = foreigns ++ mapMaybe checked_invocation compiled_abis
  let checked_file = output_directory </> (requested_output_name ++ ".checked.anf")
  Core.writeFile checked_file
    ("directives pending; checked source definitions:\n" ++
     render_checked_exports compiled_abis checked_definitions)
  integer_less_name <-
    toResolvedNames
      (NS (mkNamespace "Prelude.EqOrd") (UN (Basic "<")))
  case validate_exports export_abis of
    Left explanation => throw (UserError ("dex rejected exports: " ++ explanation))
    Right () => pure ()
  let live_definitions = filter (\definition => elem (fst definition) reachable) checked_definitions
  let requirements = checked_runtime_requirements live_definitions ++
        map (\field => RequiresRuntime "managed-activity-fields" field.field_name) activity_fields
  -- LongValue parameters/results require paired import/export layout. Keep
  -- them in the existing managed boundary, including pure exports without a
  -- directive; the narrow direct lowerer counts one word per source argument.
  let wide_export = any (\entry => entry.result_type == LongValue ||
        elem LongValue entry.parameter_types) export_abis
  let managed_export_boundary = elem "managed-exports" directives || wide_export || captures_runnable
  -- The checked command contract selects the managed runtime, except when
  -- the checked graph actually uses the separate framework/reference ABI.
  -- A declaration's spelling or the accidental presence of argv is not a mode.
  let command_entry = case export_abis of
        [entry] => entry.effect == PrimitiveIOForeign && entry.result_type == VoidValue && null entry.parameter_types
        _ => False
  let framework_calls = any (\foreign => elem (fst foreign) reachable) foreigns
  -- An explicit checked-export boundary wins over automatic command selection.
  -- In particular, a lone IO Unit export is not necessarily an ART main entry.
  let framework_adapter = any (\directive => case words directive of
        "extends" :: _ => True
        "activity" :: _ => True
        "override" :: _ => True
        "callback" :: _ => True
        _ => False) directives
  let managed_command = command_entry && not framework_calls &&
                        not managed_export_boundary && not framework_adapter
  -- A scalar-only Text export can require operations owned by the managed
  -- Text runtime even when optimization removes all ordinary constructors.
  -- Select from the checked graph, retaining the same pure ABI and refusals.
  let managed_pure_text = any managed_constructor_definition live_definitions ||
        any (\requirement => requirement.facility == "unicode-text-order" ||
          requirement.facility == "text-concatenation") requirements
  plan <-
    if managed_command
      then case managed_plan requested_output_name native_services export_abis reachable (anf resolved_compile_data) of
        Left explanation => throw (UserError ("dex rejected checked runtime: " ++ explanation))
        Right accepted => pure accepted
      else if not managed_export_boundary &&
              all pure_text_abi export_abis && managed_pure_text
        then do
          case native_services of
            Just _ => throw (UserError "Managed pure Text exports do not accept a JNI map")
            Nothing => pure ()
          if any (\directive => not (null (words directive))) directives
            then throw (UserError "Managed pure Text exports cannot declare a framework adapter")
            else pure ()
          case managed_text_plan export_abis reachable (anf resolved_compile_data) of
            Left explanation => throw (UserError ("dex rejected checked pure Text runtime: " ++ explanation))
            Right accepted => pure accepted
      else do
        methods <- if managed_export_boundary
          then case managed_exports_plan indexed specialize activity_fields native_services foreigns export_abis reachable checked_definitions of
            Left explanation => throw (UserError ("dex rejected managed exports: " ++ explanation))
            Right accepted => pure accepted.methods
          else case lower_exports integer_less_name calls compiled_abis (anf resolved_compile_data) of
            Left explanation => throw (UserError ("dex rejected checked program: " ++ explanation))
            Right accepted => pure accepted
        -- The JNI map was independently parsed above. It selects native
        -- declarations; it is not a framework callback declaration.
        let callback_directives = if managed_export_boundary
              then filter (\directive => directive /= "managed-exports" && directive /= "experimental-indexed-closures" &&
                directive /= "experimental-specialize-final" &&
                not (isPrefixOf (unpack "jni-map=") (unpack directive)) &&
                not (isPrefixOf (unpack "managed-field ") (unpack directive))) directives
              else directives
        case with_interface_callbacks "LIdric/Generated;" methods callback_directives of
          Left explanation => throw (UserError ("dex rejected callback: " ++ explanation))
          Right accepted => pure ({ fields := accepted.fields ++ activity_field_declarations activity_fields } accepted)
  let class_plans : List FilePlan = relocate_generated_classes generated_owner
        ([plan] ++ (if captures_runnable then [managed_runnable_class] else []))
  finalized <-
    case traverse finalize_file_plan class_plans of
      Left explanation => throw (UserError ("dex layout rejected plan: " ++ explanation))
      Right accepted => pure accepted
  bytes <-
    case encode_finalized_classes finalized of
      Left explanation => throw (UserError ("dex encoder rejected plan: " ++ explanation))
      Right encoded => pure encoded
  let dex_file = output_directory </> (requested_output_name ++ ".dex")
  let plan_file = output_directory </> (requested_output_name ++ ".dex.plan")
  let smali_file = output_directory </> (requested_output_name ++ ".smali")
  write_result <- coreLift (write_dex dex_file bytes)
  case write_result of
    Left explanation => throw (UserError ("Could not write DEX: " ++ explanation))
    Right () => pure ()
  Core.writeFile checked_file
    ("directives:\n" ++ unlines declared_directives ++ "\n" ++
     render_checked_exports compiled_abis (anf resolved_compile_data))
  Core.writeFile plan_file (concatMap (render_file_plan . finalized_plan) finalized)
  case finalized of
    generated :: callback :: _ => do
      Core.writeFile smali_file (render_finalized_smali generated)
      Core.writeFile (output_directory </> (requested_output_name ++ ".captured-runnable.smali"))
        (render_finalized_smali callback)
    generated :: _ => Core.writeFile smali_file (render_finalized_smali generated)
    [] => throw (UserError "DEX finalized no checked classes")
  Core.writeFile (output_directory </> (requested_output_name ++ ".runtime.tsv"))
    (render_runtime_requirements (if managed_command then "managed-command" else "checked-platform")
      requirements (concatMap (methods . finalized_plan) finalized))
  if null activity_fields then pure () else
    Core.writeFile (output_directory </> (requested_output_name ++ ".field-types.tsv"))
      ("field\treceiver_source_type\tclosed_payload_source_type\tgetter\tsetter\n" ++ unlines field_receipts)
  pure (Just dex_file)

private
execute_dex :
  Ref Ctxt Defs -> Ref Syn SyntaxInfo -> String -> ClosedTerm -> Core ()
execute_dex definitions syntax temporary_directory term =
  throw
    (UserError
      ("dex emits classes.dex application code. Execute it with ART/Dalvik " ++
       "or package it into an APK; host Chez execution is not a fallback."))

public export
dex_codegen : Codegen
dex_codegen = MkCG compile_dex execute_dex Nothing Nothing
