import Common
import NetMeterKit

MainActor.assumeIsolated { Agent.run(NetMeterFeature()) }
