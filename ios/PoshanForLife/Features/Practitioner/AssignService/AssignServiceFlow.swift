import SwiftUI

/// IOS-20: assign a catalogue service to a patient (Practitioner/Admin).
/// One sheet, four steps on a NavigationStack, so Back always works:
///   1. service type   2. catalogue item (IOS-15's picker, published only)
///   3. start date, price, notes   4. confirm, then a receipt.
/// Submitting creates an order (a financial record), so it only ever happens
/// from the explicit "Confirm assignment" button on step 4.
struct AssignServiceFlow: View {

    @StateObject private var viewModel: AssignServiceViewModel
    private let catalogueRepository: CatalogueRepository

    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    init(
        patientId: String,
        patientName: String,
        programmesRepository: ProgrammesRepository,
        catalogueRepository: CatalogueRepository
    ) {
        _viewModel = StateObject(wrappedValue: AssignServiceViewModel(
            patientId: patientId,
            patientName: patientName,
            repository: programmesRepository
        ))
        self.catalogueRepository = catalogueRepository
    }

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            Group {
                if let receipt = viewModel.receipt {
                    AssignReceiptView(receipt: receipt, patientName: viewModel.patientName) { dismiss() }
                } else {
                    typeStep
                }
            }
            .navigationDestination(for: AssignServiceViewModel.Step.self) { step in
                switch step {
                case .pickItem:
                    CatalogueView(
                        repository: catalogueRepository,
                        initialType: viewModel.serviceType,
                        dismissesOnSelect: false
                    ) { item in
                        viewModel.select(item)
                    }
                case .details:
                    AssignDetailsStep(viewModel: viewModel)
                case .confirm:
                    AssignConfirmStep(viewModel: viewModel)
                }
            }
        }
        .interactiveDismissDisabled(viewModel.submitState == .submitting)
    }

    // MARK: Step 1

    private var typeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Assigning to")
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.onBackground.opacity(0.7))
                    Text(viewModel.patientName)
                        .font(.displayFont(.semibold, size: 20))
                        .foregroundStyle(theme.onBackground)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("What kind of service?")
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.onBackground.opacity(0.7))
                    Picker("Service type", selection: $viewModel.serviceType) {
                        ForEach(ServiceType.allCases) { type in
                            Text(type.label).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("assign-service-type")
                }

                Button {
                    viewModel.path.append(.pickItem)
                } label: {
                    Text("Choose a \(viewModel.serviceType.label.lowercased())")
                        .font(.displayFont(.semibold, size: 16))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(theme.primary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(theme.onPrimary)
                }
                .accessibilityIdentifier("assign-choose-item")
            }
            .padding(16)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Assign service")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }
}

// MARK: - Step 3: details

private struct AssignDetailsStep: View {
    @ObservedObject var viewModel: AssignServiceViewModel
    @Environment(\.appTheme) private var theme
    @FocusState private var focused: Field?

    private enum Field { case price, notes }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let item = viewModel.selectedItem {
                    AssignItemCard(type: viewModel.serviceType, item: item)
                }

                DatePicker("Start date", selection: $viewModel.startDate, displayedComponents: .date)
                    .font(.bodyFont(size: 15))
                    .padding(12)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityIdentifier("assign-start-date")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Price")
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.onBackground.opacity(0.7))
                    HStack(spacing: 6) {
                        Text("₹").font(.bodyFont(size: 15)).foregroundStyle(theme.onSurface.opacity(0.7))
                        TextField("0", text: $viewModel.priceText)
                            .keyboardType(.decimalPad)
                            .font(.bodyFont(size: 15))
                            .focused($focused, equals: .price)
                            .accessibilityIdentifier("assign-price")
                    }
                    .padding(12)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    if let error = viewModel.priceError {
                        Text(error).font(.bodyFont(size: 12)).foregroundStyle(theme.error)
                    } else if viewModel.priceDiffersFromCatalogue, let catalogue = viewModel.selectedItem?.priceInr {
                        Text("Overrides the catalogue price of \(CurrencyFormatter.inr(catalogue))")
                            .font(.bodyFont(size: 12))
                            .foregroundStyle(theme.onBackground.opacity(0.7))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Notes (optional)")
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.onBackground.opacity(0.7))
                    TextEditor(text: $viewModel.notes)
                        .font(.bodyFont(size: 15))
                        .focused($focused, equals: .notes)
                        .frame(minHeight: 90)
                        .padding(8)
                        .scrollContentBackground(.hidden)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityIdentifier("assign-notes")
                }

                Button {
                    focused = nil
                    viewModel.review()
                } label: {
                    Text("Review")
                        .font(.displayFont(.semibold, size: 16))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(theme.primary.opacity(viewModel.canReviewDetails ? 1 : 0.4),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(theme.onPrimary)
                }
                .disabled(!viewModel.canReviewDetails)
                .accessibilityIdentifier("assign-review")
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Step 4: confirm

private struct AssignConfirmStep: View {
    @ObservedObject var viewModel: AssignServiceViewModel
    @Environment(\.appTheme) private var theme

    private var submitting: Bool { viewModel.submitState == .submitting }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let item = viewModel.selectedItem, let price = viewModel.price {
                    VStack(alignment: .leading, spacing: 0) {
                        SummaryRow(label: "Service", value: "\(item.name) (\(viewModel.serviceType.label))")
                        SummaryRow(label: "Patient", value: viewModel.patientName)
                        SummaryRow(label: "Start date", value: AssignFormat.date(viewModel.startDate))
                        SummaryRow(label: viewModel.serviceType == .session ? "Session date" : "Expected end",
                                   value: viewModel.expectedEndDate.map(AssignFormat.date) ?? "Set by the server")
                        SummaryRow(label: "Price", value: CurrencyFormatter.inr(price),
                                   detail: viewModel.priceDiffersFromCatalogue
                                       ? item.priceInr.map { "Catalogue price \(CurrencyFormatter.inr($0))" } : nil)
                        let notes = viewModel.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !notes.isEmpty { SummaryRow(label: "Notes", value: notes) }
                    }
                    .padding(.horizontal, 16)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("assign-summary")

                    Text(price > 0
                         ? "Confirming creates an order of \(CurrencyFormatter.inr(price)) for \(viewModel.patientName), with an activation transaction."
                         : "Confirming creates a free order for \(viewModel.patientName).")
                        .font(.bodyFont(size: 13))
                        .foregroundStyle(theme.onBackground.opacity(0.75))
                }

                if case .failure(let message, let canPickAnother) = viewModel.submitState {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.bodyFont(size: 14))
                            .foregroundStyle(theme.error)
                            .accessibilityIdentifier("assign-error")
                        if canPickAnother {
                            Button("Choose another service") { viewModel.pickAnother() }
                                .font(.displayFont(.semibold, size: 15))
                                .accessibilityIdentifier("assign-pick-another")
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.error.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button {
                    Task { await viewModel.confirm() }
                } label: {
                    HStack {
                        if submitting { ProgressView().tint(theme.onPrimary) } else { Text("Confirm assignment") }
                    }
                    .font(.displayFont(.semibold, size: 16))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(theme.primary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(theme.onPrimary)
                }
                .disabled(submitting)
                .accessibilityIdentifier("assign-confirm")
            }
            .padding(16)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Confirm")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(submitting)
    }
}

// MARK: - Receipt

private struct AssignReceiptView: View {
    let receipt: AssignmentReceipt
    let patientName: String
    let onDone: () -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(theme.primary)
                    .padding(.top, 12)
                Text("Service assigned")
                    .font(.displayFont(.semibold, size: 22))
                    .foregroundStyle(theme.onBackground)
                    .accessibilityIdentifier("assign-receipt-title")
                Text("\(receipt.catalogueItem?.name ?? "Service") for \(patientName)")
                    .font(.bodyFont(size: 15))
                    .foregroundStyle(theme.onBackground.opacity(0.8))
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 0) {
                    if let order = receipt.order {
                        SummaryRow(label: "Order amount", value: CurrencyFormatter.inr(order.amountInr))
                        SummaryRow(label: "Payment status", value: order.paymentStatus.capitalized)
                            .accessibilityIdentifier("assign-receipt-payment-status")
                        if let entry = order.transactions?.first, let invoice = entry.invoiceNumber {
                            SummaryRow(label: "Activation entry", value: invoice)
                        }
                    }
                    if let start = AssignmentDates.parse(receipt.startDate) {
                        SummaryRow(label: "Starts", value: AssignFormat.date(start))
                    }
                    if let end = AssignmentDates.parse(receipt.endDate) {
                        SummaryRow(label: "Ends", value: AssignFormat.date(end))
                    }
                }
                .padding(.horizontal, 16)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("assign-receipt")

                Button(action: onDone) {
                    Text("Done")
                        .font(.displayFont(.semibold, size: 16))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(theme.primary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(theme.onPrimary)
                }
                .accessibilityIdentifier("assign-done")
            }
            .padding(16)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Receipt")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
    }
}

// MARK: - Shared pieces

private struct AssignItemCard: View {
    let type: ServiceType
    let item: CatalogueItem
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: type.icon)
                .font(.system(size: 20))
                .foregroundStyle(theme.primary)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.displayFont(.semibold, size: 16))
                    .foregroundStyle(theme.onSurface)
                Text([type.label, item.durationLabel, item.priceInr.map(CurrencyFormatter.inr)]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.bodyFont(size: 12))
                    .foregroundStyle(theme.onSurface.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct SummaryRow: View {
    let label: String
    let value: String
    var detail: String? = nil
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.bodyFont(size: 14))
                .foregroundStyle(theme.onSurface.opacity(0.7))
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .font(.displayFont(.semibold, size: 15))
                    .foregroundStyle(theme.onSurface)
                    .multilineTextAlignment(.trailing)
                if let detail {
                    Text(detail)
                        .font(.bodyFont(size: 11))
                        .foregroundStyle(theme.onSurface.opacity(0.6))
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

private enum AssignFormat {
    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
