import SwiftUI

struct MetricsView: View {
    @ObservedObject var metricsVM: MetricsViewModel
    let spreadsheetId: String
    let tabName: String

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Hours Summary")
                    .font(.headline)
                Spacer()
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .disabled(metricsVM.isLoading)
            }

            if metricsVM.isLoading {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            } else {
                // Primary stats grid
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 8) {
                    MetricCard(label: "Today", value: formatHours(metricsVM.todayHours), color: .blue)
                    MetricCard(label: "This Week", value: formatHours(metricsVM.weekHours), color: .green)
                    MetricCard(label: "This Month", value: formatHours(metricsVM.monthHours), color: .orange)
                    MetricCard(label: "All Time", value: formatHours(metricsVM.allTimeHours), color: .purple)
                }

                Divider()

                // Averages
                HStack(spacing: 16) {
                    VStack(spacing: 2) {
                        Text(formatHours(metricsVM.dailyAverage))
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        Text("Daily Avg")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 2) {
                        Text(formatHours(metricsVM.weeklyAverage))
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        Text("Weekly Avg")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 2) {
                        Text("\(metricsVM.totalDaysWorked)")
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        Text("Days Tracked")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            if let error = metricsVM.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundColor(.red)
                    .lineLimit(1)
            }
        }
        .task {
            await metricsVM.loadMetrics(spreadsheetId: spreadsheetId, tab: tabName)
        }
    }

    private func refresh() {
        Task {
            await metricsVM.loadMetrics(spreadsheetId: spreadsheetId, tab: tabName)
        }
    }

    private func formatHours(_ hours: Double) -> String {
        let h = Int(hours)
        let m = Int((hours - Double(h)) * 60)
        return String(format: "%dh %02dm", h, m)
    }
}

struct MetricCard: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundColor(color)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(color.opacity(0.08))
        )
    }
}
