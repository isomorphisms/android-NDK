module TestPacked
import Data.List
import Backend.DEX.IR
import Backend.DEX.Encode
import Backend.DEX.Smali

test_method : String -> Int -> List Instruction -> MethodPlan
test_method name selector initial =
  let answer = MkRegister 0
      argument = MkRegister selector
      integer = ExistingValue IntegerValue
   in MkMethodPlan name name 1 [integer] integer (selector + 1)
        (initial ++ [PackedDispatch argument [MkLabel 0, MkLabel 1],
                     IntegerConstant answer (-1), ReturnInteger answer,
                     Mark (MkLabel 0), IntegerConstant answer 4, ReturnInteger answer,
                     Mark (MkLabel 1), IntegerConstant answer 5, ReturnInteger answer])

main : IO ()
main = do
  let selector = MkRegister 0
  let packed = PackedDispatch selector [MkLabel 0]
  let one = Mark (MkLabel 0)
  printLn (encode_instructions [] [] [PackedDispatch selector [], ReturnVoid])
  printLn (encode_instructions [] [] [packed, ReturnVoid])
  printLn (encode_instructions [] [] [packed, ReturnVoid, one])
  printLn (encode_instructions [] [] [one, ReturnVoid, packed])
  printLn (encode_instructions [] [] [one, packed, ReturnVoid])
  printLn (encode_instructions [] [] [PackedDispatch (MkRegister 256) [MkLabel 0], one, ReturnVoid])
  printLn (encode_instructions [] [] [PackedDispatch selector (replicate 65536 (MkLabel 0)), one, ReturnVoid])
  let sample = MkFilePlan "LTestPacked;"
        [test_method "atEven" 1 [], test_method "atOdd" 1 [IntegerConstant selector 0], test_method "high" 256 []]
  putStr (render_smali sample)
  case encode_dex sample of
    Left err => putStrLn err
    Right bytes => do
      result <- write_dex "sample.dex" bytes
      printLn result
