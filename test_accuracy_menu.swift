import Foundation
@main struct AccuracyMenu {
 static func main() throws{
 let value:[String:Any]=["version":"gemma-native-1","instance_id":"owned","provider":"ollama","model":"demo:7b","model_ready":true,"connected":true,"active":[["model_match":false,"fragments":0]],"recent":[],"runner":["active":false,"available":true],"total_input":3,"total_output":5,"input_reports":1,"output_reports":1,"finished":1,"counts_missing":0]
 let data=try JSONSerialization.data(withJSONObject:value)
 guard let snapshot=MenuBarSnapshot.decode(data,instanceID:"owned") else{fatalError("invalid fixture")}
 let result=MenuBarPresentation.make(snapshot)
 precondition(result.status.contains("Model mismatch")&&result.status.contains("excluded"),result.status)
 print("PASS: mismatched routed request menu-bar status")
 }
}
