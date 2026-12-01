import { createElement } from 'lwc';
import QuoteBuilder from 'c/quoteBuilder';
import getQuote from '@salesforce/apex/QuoteBuilderController.getQuote';
import searchProducts from '@salesforce/apex/QuoteBuilderController.searchProducts';
import saveLines from '@salesforce/apex/QuoteBuilderController.saveLines';
import submitForApproval from '@salesforce/apex/QuoteBuilderController.submitForApproval';
import generatePdf from '@salesforce/apex/QuoteBuilderController.generatePdf';
import { mockNavigate } from 'lightning/navigation';

jest.mock(
    '@salesforce/apex/QuoteBuilderController.getQuote',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/QuoteBuilderController.searchProducts', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/QuoteBuilderController.saveLines', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/QuoteBuilderController.submitForApproval', () => ({ default: jest.fn() }), {
    virtual: true
});
jest.mock('@salesforce/apex/QuoteBuilderController.generatePdf', () => ({ default: jest.fn() }), { virtual: true });

jest.mock(
    'lightning/navigation',
    () => {
        const Navigate = Symbol('Navigate');
        const navigateSpy = jest.fn();
        const NavigationMixin = (Base) =>
            class extends Base {
                [Navigate](pageRef) {
                    navigateSpy(pageRef);
                }
            };
        NavigationMixin.Navigate = Navigate;
        return { NavigationMixin, mockNavigate: navigateSpy };
    },
    { virtual: true }
);

const TOAST = 'lightning__showtoast';
const QUOTE_ID = 'a01000000000001AAA';

const view = (overrides = {}) => ({
    quote: { Id: QUOTE_ID, Name: 'Q-00001', Status__c: 'Draft' },
    lines: [
        {
            Id: 'a02000000000001AAA',
            Product__c: '01t000000000001AAA',
            Product_Name__c: 'Implementation Package',
            Product_Code__c: 'IMPL-01',
            Quantity__c: 1,
            Unit_Price__c: 1000,
            Discount_Percent__c: 10
        }
    ],
    approvalThreshold: 20,
    editable: true,
    ...overrides
});

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));
const $ = (el, id) => el.shadowRoot.querySelector(`[data-id="${id}"]`);
const $$ = (el, id) => el.shadowRoot.querySelectorAll(`[data-id="${id}"]`);

function mount() {
    const el = createElement('c-quote-builder', { is: QuoteBuilder });
    el.recordId = QUOTE_ID;
    document.body.appendChild(el);
    return el;
}

function changeLine(el, field, value) {
    const input = el.shadowRoot.querySelector(`lightning-input[data-field="${field}"]`);
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
}

describe('c-quote-builder', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.useRealTimers();
    });

    it('renders lines and live totals', async () => {
        const el = mount();
        getQuote.emit(view());
        await flush();

        expect($$(el, 'row')).toHaveLength(1);
        expect($(el, 'total').querySelector('lightning-formatted-number').value).toBe(900);
        expect($(el, 'approval-warning')).toBeNull();
        expect($(el, 'save').disabled).toBe(true);
        expect($(el, 'submit').label).toBe('Approve quote');
    });

    it('warns when a discount goes above the threshold', async () => {
        const el = mount();
        getQuote.emit(view());
        await flush();

        changeLine(el, 'discountPercent', '35');
        await flush();

        expect($(el, 'approval-warning')).not.toBeNull();
        expect($(el, 'submit').label).toBe('Submit for approval');
        expect($(el, 'save').disabled).toBe(false);
        expect($(el, 'submit').disabled).toBe(true);
    });

    it('shows a line error and blocks saving for invalid quantity', async () => {
        const el = mount();
        getQuote.emit(view());
        await flush();

        changeLine(el, 'quantity', '0');
        await flush();

        expect($(el, 'row-error').textContent).toMatch(/Quantity/);
        expect($(el, 'save').disabled).toBe(true);
    });

    it('searches products (debounced) and adds one as a line', async () => {
        jest.useFakeTimers();
        searchProducts.mockResolvedValue([
            { productId: '01t000000000002AAA', name: 'Support Plan', productCode: 'SUP-12', unitPrice: 250 }
        ]);
        const el = mount();
        getQuote.emit(view());
        await Promise.resolve();

        const search = $(el, 'search');
        search.value = 'Sup';
        search.dispatchEvent(new CustomEvent('change'));
        jest.advanceTimersByTime(300);
        await Promise.resolve();
        await Promise.resolve();

        expect(searchProducts).toHaveBeenCalledWith({ searchTerm: 'Sup' });
        $(el, 'add').click();
        await Promise.resolve();

        expect($$(el, 'row')).toHaveLength(2);
        expect($(el, 'results')).toBeNull();
    });

    it('ignores very short search terms', async () => {
        const el = mount();
        getQuote.emit(view());
        await flush();
        const search = $(el, 'search');
        search.value = 'S';
        search.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(searchProducts).not.toHaveBeenCalled();
    });

    it('saves lines as JSON', async () => {
        saveLines.mockResolvedValue(view());
        const el = mount();
        const toast = jest.fn();
        el.addEventListener(TOAST, toast);
        getQuote.emit(view());
        await flush();

        changeLine(el, 'quantity', '3');
        await flush();
        $(el, 'save').click();
        await flush();

        const args = saveLines.mock.calls[0][0];
        expect(args.quoteId).toBe(QUOTE_ID);
        expect(JSON.parse(args.linesJson)[0]).toMatchObject({ id: 'a02000000000001AAA', quantity: 3, unitPrice: 1000 });
        expect(toast.mock.calls[0][0].detail.variant).toBe('success');
    });

    it('removes a line', async () => {
        const el = mount();
        getQuote.emit(view());
        await flush();
        $(el, 'remove').click();
        await flush();
        expect($(el, 'empty')).not.toBeNull();
        expect($(el, 'save').disabled).toBe(false);
    });

    it('submits for approval and reports the result', async () => {
        submitForApproval.mockResolvedValue('Pending Approval');
        const el = mount();
        const toast = jest.fn();
        el.addEventListener(TOAST, toast);
        getQuote.emit(view());
        await flush();

        $(el, 'submit').click();
        await flush();

        expect(submitForApproval).toHaveBeenCalledWith({ quoteId: QUOTE_ID });
        expect(toast.mock.calls[0][0].detail.title).toBe('Quote pending approval');
    });

    it('generates a PDF and opens the file preview when approved', async () => {
        generatePdf.mockResolvedValue('069000000000001AAA');
        const el = mount();
        getQuote.emit(view({ quote: { Id: QUOTE_ID, Status__c: 'Approved' }, editable: false }));
        await flush();

        expect($(el, 'search')).toBeNull();
        expect($(el, 'pdf').disabled).toBe(false);
        $(el, 'pdf').click();
        await flush();

        const nav = mockNavigate.mock.calls[0][0];
        expect(nav.attributes.pageName).toBe('filePreview');
        expect(nav.state.selectedRecordId).toBe('069000000000001AAA');
    });

    it('shows an error toast when an action fails', async () => {
        submitForApproval.mockRejectedValue({ body: { message: 'Add at least one line before submitting.' } });
        const el = mount();
        const toast = jest.fn();
        el.addEventListener(TOAST, toast);
        getQuote.emit(view());
        await flush();
        $(el, 'submit').click();
        await flush();
        expect(toast.mock.calls[0][0].detail).toMatchObject({
            variant: 'error',
            message: 'Add at least one line before submitting.'
        });
    });

    it('shows wire errors', async () => {
        const el = mount();
        getQuote.error({ message: 'Insufficient access' });
        await flush();
        expect($(el, 'error').textContent).toBe('Insufficient access');
    });
});
